// Port of src/features/discover/components/DiscoverSection.tsx
// DiscoverSection.tsx:38-43; MarketList.tsx:58-73; MarketCell.tsx:22,46-47,65-135.
// Sections follow the Firestore surface; loading cards preserve RN's dimensions.
import SwiftUI
import UIKit

struct DiscoverSections: View {
  let surface: DiscoverSurfaceStore
  @Environment(AppRouter.self) private var router
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var selectedEvent: PolymarketEvent?
  @AppStorage(.hasSeenPerpsExplainSheet) private var hasSeenPerpsExplainSheet: Bool
  @State private var showingPerpsExplain = false
  @State private var pendingPerpsDestination: AppRouter.PerpsDestination?
  @State private var selectedPerpsMarket: PerpsMarket?
  @State private var requestedPerpsPosition: String?
  @State private var showingPerpsPosition = false
  @State private var expandedPredictionSections: Set<String> = []
  let tab: String
  let scrollToTop: Int
  var isActive = true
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
        LazyVStack(alignment: .leading, spacing: 32) {
          ForEach(sections) { section in
            if ["market_pill.carousel", "market_tile.carousel", "market_tile.grid"].contains(section.display ?? ""),
               let placement = section.placement {
              let isPerp = surface.placementSources[placement] == "hyperliquid"
              let tokenItems = isPerp ? nil : surface.tokens[placement]
              let perpItems = isPerp ? surface.perpItems(placement) : nil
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
                        ForEach(Array(tokenItems.prefix(section.limit ?? tokenItems.count))) { token in
                          Button { onSelect(token) } label: { DiscoverTokenCard(token: token, tile: true, flexible: true, isActive: isActive && router.selectedTab == .discover) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                      } else if let perpItems {
                        ForEach(Array(perpItems.prefix(section.limit ?? perpItems.count))) { market in
                          Button { navigateToPerps(.market(market)) } label: { DiscoverPerpCard(market: market, tile: true, flexible: true, isActive: isActive && router.selectedTab == .discover) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                      } else {
                        ForEach(0..<4) { _ in BlockSkeleton(borderRadius: 24).frame(height: 186) }
                      }
                    }.padding(.horizontal, 12)
                  } else {
                    ScrollView(.horizontal) {
                      LazyHStack(spacing: 12) {
                        if let tokenItems {
                          ForEach(Array(tokenItems.prefix(section.limit ?? tokenItems.count))) { token in
                            Button { onSelect(token) } label: { DiscoverTokenCard(token: token, tile: isTile, isActive: isActive && router.selectedTab == .discover) }
                              .buttonStyle(.pressAnimation(scaleTo: 0.96))
                          }
                        } else if let perpItems {
                          ForEach(Array(perpItems.prefix(section.limit ?? perpItems.count))) { market in
                            Button { navigateToPerps(.market(market)) } label: { DiscoverPerpCard(market: market, tile: isTile, isActive: isActive && router.selectedTab == .discover) }
                              .buttonStyle(.plain)
                          }
                        } else {
                          ForEach(0..<5) { _ in
                            BlockSkeleton(borderRadius: isTile ? 24 : 99)
                              .frame(width: isTile ? 176 : 220, height: isTile ? 186 : 68)
                          }
                        }
                      }.scrollTargetLayout().padding(.horizontal, 12)
                    }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
                  }
                }
              }
            } else if section.display == "market_cell.list", let placement = section.placement {
              let items = surface.tokens[placement]
              let perpItems = surface.perpItems(placement)
              if (surface.placementSources[placement] != "hyperliquid" || remoteConfig.bool("perps_enabled")) &&
                  (items == nil && perpItems == nil || !(items?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true)) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section, root: surface.placementSources[placement] == "hyperliquid" ? "perps" : "tokens",
                        loaded: !(items?.isEmpty ?? true) || !(perpItems?.isEmpty ?? true))
                  LazyVStack(spacing: 8) {
                    if let items {
                      ForEach(Array(items.prefix(section.limit ?? items.count))) { token in
                        Button { onSelect(token) } label: { DiscoverMarketRow(token: token, isActive: isActive && router.selectedTab == .discover) }
                          .buttonStyle(.pressAnimation(scaleTo: 0.96))
                      }
                    } else if let perpItems {
                      ForEach(Array(perpItems.prefix(section.limit ?? perpItems.count))) { market in
                        Button { navigateToPerps(.market(market)) } label: {
                          DiscoverPerpRow(market: market, isActive: isActive && router.selectedTab == .discover)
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
                    LazyHStack(spacing: 12) {
                      if let items {
                        ForEach(Array(items.prefix(section.limit ?? items.count))) { event in
                          DiscoverPredictionCard(event: event, isActive: isActive && router.selectedTab == .discover) { selectedEvent = event }
                        }
                      } else {
                        ForEach(0..<5) { _ in BlockSkeleton(borderRadius: 30).frame(width: 280, height: 280) }
                      }
                    }.scrollTargetLayout().padding(.horizontal, 12)
                  }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
                }
              }
            } else if ["prediction_tile.carousel", "prediction_tile.grid", "prediction_event_card.carousel", "prediction_event_card.list"].contains(section.display ?? ""),
                      remoteConfig.bool("polymarket_enabled") || ExperimentalFlags.isOn(.polymarket),
                      let placement = section.placement {
              let items = surface.predictions[placement]
              let isList = section.display == "prediction_event_card.list"
              let isGrid = section.display == "prediction_tile.grid"
              let isEvent = section.display?.hasPrefix("prediction_event_card.") == true
              if items == nil || !(items?.isEmpty ?? true) {
                VStack(alignment: .leading, spacing: 20) {
                  title(section, root: "predictions", loaded: items?.isEmpty == false)
                  if let items {
                    let visible = expandedPredictionSections.contains(section.id) ? items : Array(items.prefix(section.limit ?? items.count))
                    if isList {
                      LazyVStack(spacing: 8) {
                        ForEach(visible) { event in
                          Button { selectedEvent = event } label: { DiscoverPredictionEventCard(event: event, isActive: isActive && router.selectedTab == .discover) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                        if visible.count < items.count {
                          Button { expandedPredictionSections.insert(section.id) } label: {
                            HStack(spacing: 8) {
                              RText("\u{100188}", .mini11, weight: .black, token: .labelQuaternary)
                                .frame(width: 20, height: 20).background(RColor.fill, in: Circle())
                              RText(L.t("discover.show_more"), .body17, weight: .bold, token: .labelTertiary)
                            }.frame(height: 44)
                          }.buttonStyle(.plain)
                        }
                      }.padding(.horizontal, 12)
                    } else if isGrid {
                      LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(visible) { event in
                          Button { selectedEvent = event } label: { DiscoverPredictionEventCard(event: event, isActive: isActive && router.selectedTab == .discover) }
                            .buttonStyle(.pressAnimation(scaleTo: 0.96))
                        }
                      }.padding(.horizontal, 12)
                    } else {
                      ScrollView(.horizontal) {
                        LazyHStack(spacing: isEvent ? 8 : 12) {
                          ForEach(visible) { event in
                            Button { selectedEvent = event } label: { DiscoverPredictionEventCard(event: event, isActive: isActive && router.selectedTab == .discover) }
                              .buttonStyle(.pressAnimation(scaleTo: 0.96))
                              .frame(width: isEvent ? UIScreen.main.bounds.width - (visible.count == 1 ? 24 : 30) : (UIScreen.main.bounds.width - 48) / 2)
                          }
                        }.scrollTargetLayout().padding(.horizontal, 12)
                      }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned)
                    }
                  } else {
                    BlockSkeleton(borderRadius: 26).frame(height: 224).padding(.horizontal, 12)
                  }
                }
              }
            }
          }
        }
        // RN DiscoverSection.tsx:42 uses 20pt; compensate for SwiftUI's taller heading line box.
        .padding(.top, 12)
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
    .task(id: "\(isActive):\(scenePhase):\(router.selectedTab)") {
      guard isActive, router.selectedTab == .discover, scenePhase == .active else { return }
      // RN predictionsPlacementStore.ts:28-39 uses a two-minute stale window.
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(120)) } catch { return }
        await surface.refreshPredictionPlacements()
      }
    }
    .scrollIndicators(.hidden)
    // PolymarketEventScreen.tsx:262-300 uses the event background behind the fixed handle.
    .panModalSheet(item: $selectedEvent, topOffset: 0, cornerRadius: screenCornerRadius,
                   backdropOpacity: 1, background: colorScheme == .dark ? RColor.Polymarket.fundingBackgroundDark : RColor.surfaceSecondary,
                   showsHandle: true, transitionDuration: 0.3, springDamping: 1) { event in
      PolymarketEventScreen(eventId: event.id, initialEvent: event)
    }
    .panModalSheet(isPresented: $showingPerpsExplain, onDismiss: {
      hasSeenPerpsExplainSheet = true
      let destination = pendingPerpsDestination
      pendingPerpsDestination = nil
      openPerps(destination)
    }, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8, background: .clear,
       showsHandle: false, transitionDuration: 0.3, springDamping: 1) {
      PerpsExplainSheet()
    }
    .panModalSheet(item: $selectedPerpsMarket, onDismiss: {
      if requestedPerpsPosition != nil { showingPerpsPosition = true }
    }, topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1,
       background: perpsBackground, transitionDuration: 0.3, springDamping: 1) { market in
      PerpsDetailScreen(symbol: market.symbol, initialMarket: market) { symbol in
        requestedPerpsPosition = symbol
        selectedPerpsMarket = nil
      }
      .environment(PerpsStore.shared)
      .task(id: scenePhase) {
        guard scenePhase == .active else { return }
        // RN liveTokensStore.ts:117-125: perps detail uses the default tier.
        await PerpsStore.shared.subscribeMidPrices(fast: false)
      }
    }
    .panModalSheet(isPresented: $showingPerpsPosition, onDismiss: { requestedPerpsPosition = nil },
                   topOffset: 0, cornerRadius: screenCornerRadius, backdropOpacity: 1,
                   background: perpsBackground, showsHandle: false, transitionDuration: 0.3,
                   springDamping: 1, avoidsKeyboard: false) {
      PerpsNavigator(destination: nil, initialPosition: requestedPerpsPosition)
    }
    }
  }

  private func title(_ section: DiscoverSurfaceNode, root: String, loaded: Bool) -> some View {
    let localized = L.t("discover.sections.\(section.id)")
    let canNavigate = loaded && section.destination?.first == root
    return Button {
      switch root {
      case "tokens": onTapSearch()
      case "predictions":
        let segments = Array((section.destination ?? []).dropFirst())
        router.present(.polymarket(page: .browse, destination: nil, category: segments.first,
                                   sportsScope: segments.first == "sports" ? (segments.dropFirst().first ?? "live") : nil))
      default: navigateToPerps((section.destination?.count ?? 0) > 1 ? .search : nil)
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

  private func navigateToPerps(_ destination: AppRouter.PerpsDestination? = nil) {
    // RN navigation/prefetchRegistry.ts:18-20 warms the market at navigation intent.
    if case .market(let market) = destination { PerpsStore.shared.prefetchCandles(symbol: market.symbol) }
    if hasSeenPerpsExplainSheet {
      openPerps(destination)
    } else {
      pendingPerpsDestination = destination
      showingPerpsExplain = true
    }
  }

  private func openPerps(_ destination: AppRouter.PerpsDestination?) {
    if case .market(let market) = destination { selectedPerpsMarket = market }
    else { router.present(.perps(destination)) }
  }
}

private struct DiscoverScrollOffsetKey: PreferenceKey {
  static let defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
// RN hyperliquidPriceService.ts:8-22 and hyperliquidMarketsStore.ts:198-214 share prices by dex.
@MainActor @Observable private final class DiscoverPerpPrices {
  static let shared = DiscoverPerpPrices()
  private(set) var prices: [String: [String: String]] = [:]
  private var subscribers: [String: Int] = [:]
  private var tasks: [String: Task<Void, Never>] = [:]

  func subscribe(dex: String) async {
    subscribers[dex, default: 0] += 1
    if tasks[dex] == nil {
      tasks[dex] = Task {
        while !Task.isCancelled {
          let mids: [String: String]? = try? await HyperliquidInfoClient().request(["type": "allMids", "dex": dex])
          guard !Task.isCancelled else { return }
          if let mids { prices[dex, default: [:]].merge(mids) { _, new in new } }
          do { try await Task.sleep(for: LiveTokenStore.refreshInterval) } catch { return }
        }
      }
    }
    defer {
      let remaining = (subscribers[dex] ?? 1) - 1
      if remaining == 0 {
        subscribers[dex] = nil
        tasks.removeValue(forKey: dex)?.cancel()
      } else {
        subscribers[dex] = remaining
      }
    }
    while !Task.isCancelled {
      do { try await Task.sleep(for: .seconds(3600)) } catch { return }
    }
  }
}


private struct DiscoverPerpCard: View {
  let market: PerpsMarket
  let tile: Bool
  var flexible = false
  let isActive: Bool
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices = DiscoverPerpPrices.shared
  private var price: String {
    livePrices.prices[market.dex]?[market.symbol] ?? livePrices.prices[market.dex]?[market.asset.name] ?? market.price
  }
  private var accent: Color {
    guard let hex = market.metadata?.colors.color ?? market.metadata?.colors.fallbackColor,
          let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
      return RColor.Wallet.perpFallback
    }
    return Color(hex: value)
  }

  private var change: Double {
    let previous = Double(market.context.prevDayPx) ?? 0
    return previous > 0 ? ((Double(price) ?? 0) / previous - 1) * 100 : 0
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
          DiscoverPerpSparkline(market: market, price: price, isActive: isActive).frame(height: 52).padding(.top, 6)
          Spacer(minLength: 0)
          VStack(alignment: .leading, spacing: 12) {
            RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .bold, numberOfLines: 1)
            RText(perpsAssetPrice(price), .sub15, weight: .bold, token: .labelSecondary)
          }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 18)
        .frame(maxWidth: flexible ? .infinity : nil, minHeight: 186, maxHeight: 186, alignment: .topLeading)
        .frame(width: flexible ? nil : 176)
        .background {
          RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(colorScheme == .dark ? RColor.Wallet.discoverSurface.opacity(0.4) : RColor.Wallet.white92)
            .overlay {
              RoundedRectangle(cornerRadius: 24, style: .continuous)
                // src/features/discover/components/markets/cards/MarketTileCard.tsx:109-110.
                .fill(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(colorScheme == .dark ? 0.16 : 0.06), .clear],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
          .strokeBorder((colorScheme == .dark ? RColor.Wallet.white05 : RColor.Wallet.white80), lineWidth: 5.0 / 3))
        .shadow(color: (colorScheme == .dark ? RColor.Wallet.black16 : RColor.Wallet.black06), radius: 24, y: 4)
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
          Capsule().fill(colorScheme == .dark ? RColor.Wallet.discoverSurface.opacity(0.3) : .clear)
            .overlay {
              // src/features/discover/components/markets/cards/MarketPill.tsx:108-109.
              Capsule().fill(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(colorScheme == .dark ? 0.16 : 0.06), .clear],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .overlay(Capsule().strokeBorder((colorScheme == .dark ? RColor.Wallet.white05 : RColor.Wallet.white80)))
      }
    }
    .task(id: "\(market.dex)-\(scenePhase)-\(isActive)") {
      guard isActive && scenePhase == .active else { return }
      await livePrices.subscribe(dex: market.dex)
    }
  }

  private func icon(size: CGFloat) -> some View {
    DiscoverPerpIcon(market: market, size: size, badgeOnRight: !tile)
  }
  private var priceText: some View {
    RText(perpsAssetPrice(price), .caption13, weight: .bold, token: .labelSecondary)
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
    guard let hex = market.metadata?.colors.color ?? market.metadata?.colors.fallbackColor,
          let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else {
      return RColor.Wallet.perpFallback
    }
    return Color(hex: value)
  }
  var body: some View {
    RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: size - 8)
      .frame(width: size, height: size)
      .overlay(Circle().strokeBorder(accent, lineWidth: 8 / 3))
      .overlay(alignment: badgeOnRight ? .topTrailing : .topLeading) {
        RText("\(market.asset.maxLeverage)x", .mini11, weight: .heavy, color: .black)
          .padding(5).background(accent, in: RoundedRectangle(cornerRadius: 8))
          .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(RColor.Wallet.white24))
          .offset(x: badgeOnRight ? 4 : -4, y: -4)
      }
  }
}

// hyperliquidLineChartsStore.ts:34-49: one-day, one-hour candle closes.
private struct DiscoverPerpSparkline: View {
  let market: PerpsMarket
  let price: String
  let isActive: Bool
  @Environment(\.scenePhase) private var scenePhase
  @State private var points: [DiscoverChartPoint] = []
  private var positive: Bool { (Double(price) ?? 0) >= (Double(market.context.prevDayPx) ?? 0) }
  var body: some View {
    ZStack {
      // src/features/charts/line/compact/CompactLineChartRenderer.ts:197-208.
      DiscoverSparkline(points: points, filled: true)
        .fill(LinearGradient(colors: [(positive ? RColor.positive : RColor.negative).reinterpretedAsSRGB().opacity(0.35), .clear],
                             startPoint: .top, endPoint: .bottom))
      DiscoverSparkline(points: points)
        .stroke((positive ? RColor.positive : RColor.negative).reinterpretedAsSRGB(), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
    }
      .task(id: "\(market.symbol)-\(scenePhase)-\(isActive)") {
        guard isActive && scenePhase == .active else { return }
        let symbol = market.symbol
        if let result = await DiscoverChartCache.load(key: "perp:\(symbol)", fetch: {
          let end = Int64(Date().timeIntervalSince1970 * 1000)
          guard let candles: [PerpsCandle] = try? await HyperliquidInfoClient().request(["type": "candleSnapshot", "req": [
            "coin": symbol, "interval": "1h", "startTime": end - 86_400_000, "endTime": end
          ]]) else { return nil }
          return candles.filter { $0.T > end - 86_400_000 && $0.T < end }
            .sorted { $0.T < $1.T }.compactMap { candle in
              Double(candle.c).map { DiscoverChartPoint(time: Double(candle.T) / 1000, price: Double(Float($0))) }
            }
        }), !Task.isCancelled, points != result { points = result }
      }
  }
}

private struct DiscoverPerpRow: View {
  let market: PerpsMarket
  let isActive: Bool
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices = DiscoverPerpPrices.shared
  private var price: String {
    livePrices.prices[market.dex]?[market.symbol] ?? livePrices.prices[market.dex]?[market.asset.name] ?? market.price
  }
  private var change: Double {
    let previous = Double(market.context.prevDayPx) ?? 0
    return previous > 0 ? ((Double(price) ?? 0) / previous - 1) * 100 : 0
  }
  var body: some View {
    HStack(spacing: 12) {
      DiscoverPerpIcon(market: market, size: 40, badgeOnRight: true)
      VStack(alignment: .leading, spacing: 12) {
        RText(market.symbol.components(separatedBy: ":").last ?? market.symbol, .body17, weight: .heavy, numberOfLines: 1)
        HStack(spacing: 8) {
          RText(perpsAssetPrice(price), .sub15, weight: .bold, token: .labelSecondary)
          RText(String(format: "%@ %.2f%%", change >= 0 ? "↑" : "↓", abs(change)), .sub15, weight: .bold,
                color: change >= 0 ? RColor.positive : RColor.negative)
        }
      }
      Spacer(minLength: 0)
      DiscoverPerpSparkline(market: market, price: price, isActive: isActive).frame(width: 64, height: 34).padding(.trailing, 4)
    }
    .padding(.leading, 12).padding(.trailing, 18).frame(height: 64)
    .background(RColor.surfaceSecondaryElevated.opacity(0.4), in: RoundedRectangle(cornerRadius: 24))
    .task(id: "\(market.dex)-\(scenePhase)-\(isActive)") {
      guard isActive && scenePhase == .active else { return }
      await livePrices.subscribe(dex: market.dex)
    }
  }
}

// PredictionMarketTileCard.tsx:37-40,63-168.
private struct DiscoverPredictionCard: View {
  let event: PolymarketEvent
  let isActive: Bool
  let onPress: () -> Void
  @State private var trade: PredictionTrade?
  @State private var eventColor: PolymarketThemeColor?
  @State private var livePrices = PolymarketLivePrices()
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorMode) private var colorMode

  private var isDark: Bool { colorMode?.isDark ?? (colorScheme == .dark) }

  private var semanticAccent: Color? {
    let target = [event.title, event.ticker ?? "", event.slug ?? "", event.subtitle ?? ""].joined(separator: " ")
    let patterns: [(String, Color)] = [
      ("\\b(bitcoin|btc)\\b", RColor.PredictionAccent.bitcoin),
      ("\\b(ethereum|eth)\\b", RColor.PredictionAccent.ethereum),
      ("\\b(silver|xagusd|xag)\\b", RColor.PredictionAccent.silver),
      ("\\b(gold|xauusd|xau)\\b", RColor.PredictionAccent.gold),
      ("\\b(solana|sol)\\b", RColor.PredictionAccent.solana),
    ]
    return patterns.first { target.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }?.1
  }

  private var accent: Color {
    semanticAccent ?? (eventColor ?? PolymarketTeamColors.colorBySeed(event.id))
      .color(isDark: isDark)
  }

  private struct PredictionTrade: Identifiable {
    let market: PolymarketMarket
    let index: Int
    var id: String { "\(market.id):\(index)" }
  }

  private var outcomes: [(PolymarketMarket, Int, String, Double)] {
    let markets = (event.markets ?? []).filter {
      let resolution = $0.version == "v2" ? $0.resolutionStatus : (($0.version == nil || $0.version == "v1") && $0.umaResolutionStatus == "resolved" ? "resolved" : nil)
      return $0.active != false && $0.closed != true && resolution != "resolved" && resolution != "inactive"
    }
    guard let first = markets.first else { return [] }
    func odds(_ market: PolymarketMarket) -> Double {
      market.lastTradePrice ?? ((market.bestAsk != nil && market.bestBid != nil)
        ? ((market.bestAsk ?? 0) + (market.bestBid ?? 0)) / 2
        : (market.prices.first.flatMap(Double.init) ?? 0))
    }
    if markets.count == 1 {
      return Array(first.outcomeNames.prefix(2).enumerated()).compactMap { index, title in
        guard index < first.tokenIDs.count else { return nil }
        let price = index < first.prices.count ? Double(first.prices[index]) : nil
        return (first, index, title, price ?? odds(first))
      }
    }
    let aboveFive = markets.filter { odds($0) >= 0.05 }
    let aboveOne = markets.filter { odds($0) >= 0.01 }
    let selected = aboveFive.count >= 2 ? aboveFive : aboveOne.count >= 2 ? aboveOne : markets
    return selected.prefix(2).compactMap { market in
      guard !market.tokenIDs.isEmpty else { return nil }
      let title = [market.groupItemTitle, market.outcomeNames.first, market.question].compactMap { $0 }.first { !$0.isEmpty } ?? market.question
      return (market, 0, formatOutcomeTitle(title), market.prices.first.flatMap(Double.init) ?? odds(market))
    }
  }

  private func formatOutcomeTitle(_ title: String) -> String {
    let pattern = try? NSRegularExpression(pattern: "^([↑↓])\\s*(\\$)?\\s*(.+)$")
    let range = NSRange(title.startIndex..., in: title)
    guard let match = pattern?.firstMatch(in: title, range: range),
          let arrow = Range(match.range(at: 1), in: title),
          let value = Range(match.range(at: 3), in: title) else { return title }
    return "\(title[arrow]) $\(title[value])"
  }

  private func volumeText(_ volume: Double) -> String {
    let suffixes = ["", "K", "M", "B", "T"]
    let order = volume.isFinite && abs(volume) >= 1
      ? min(4, max(0, Int(floor(log10(abs(volume)) / 3)))) : 0
    let scaled = volume / pow(1000, Double(order))
    return "$" + scaled.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0))) + suffixes[order]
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
          HStack(spacing: 8) {
            if let volume = event.volume {
              RText("\(volumeText(volume)) \(L.t("market_data.vol"))", .caption13, weight: .bold, token: .labelTertiary)
            }
            if let change = outcomes.first?.0.oneDayPriceChange, (abs(change) * 1000).rounded() > 0 {
              let color = change > 0 ? RColor.positive : RColor.negative
              RText("\(change > 0 ? "􀄨" : "􀄩") \(((abs(change) * 1000).rounded() / 10).formatted())%", .caption13, weight: .bold, color: color)
            }
          }
        }
      }.padding(.horizontal, 10)
      Spacer(minLength: 0)
      VStack(spacing: 4) {
        ForEach(Array(outcomes.enumerated()), id: \.offset) { _, row in
          let price = livePrices.sell[row.0.tokenIDs[row.1]] ?? row.3
          HStack(spacing: 10) {
            Button { trade = PredictionTrade(market: row.0, index: row.1) } label: {
              VStack(spacing: 2) {
                RText(String(format: "%.0f%%", price * 100), .caption13, weight: .heavy, color: .white)
                if price > 0 { RText(String(format: "%.1fx", 1 / price), .mini11, weight: .bold, color: RColor.Wallet.white80) }
              }
              .frame(width: 60, height: 40)
              .background(accent.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
              .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(RColor.Wallet.white10, lineWidth: 2))
            }.buttonStyle(.plain)
            RText(row.2, .body17, weight: .bold, numberOfLines: 1)
            Spacer(minLength: 0)
          }
          .padding(.leading, 6).padding(.trailing, 12).frame(height: 52)
          .background(
            LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.1), .clear],
                           startPoint: .leading, endPoint: UnitPoint(x: 0.89062, y: 0.5)),
            in: RoundedRectangle(cornerRadius: 20))
          .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(
            LinearGradient(colors: isDark ? [accent.reinterpretedAsSRGB().opacity(0.08), .clear] : [accent.reinterpretedAsSRGB(), accent.reinterpretedAsSRGB()],
                           startPoint: .leading, endPoint: UnitPoint(x: 0.89062, y: 0.5)), lineWidth: 2))
        }
      }
    }
    .padding(.horizontal, 10).padding(.top, 20).padding(.bottom, 10)
    .frame(width: 280, height: 280)
    .background {
      RoundedRectangle(cornerRadius: 30)
        .fill(isDark ? Color.black : RColor.Wallet.white92)
        .overlay {
          RoundedRectangle(cornerRadius: 30)
            .fill(LinearGradient(
              stops: isDark
                ? [.init(color: accent.reinterpretedAsSRGB().opacity(0.24), location: 0.17824), .init(color: .clear, location: 0.58889)]
                : [.init(color: accent.reinterpretedAsSRGB().opacity(0.06), location: 0), .init(color: .clear, location: 1)],
              startPoint: .topLeading,
              endPoint: isDark ? .bottomTrailing : UnitPoint(x: 1, y: 0.72)))
        }
    }
    .clipShape(RoundedRectangle(cornerRadius: 30))
    .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(
      LinearGradient(
        stops: isDark
          ? [.init(color: accent.reinterpretedAsSRGB().opacity(0.08), location: 0), .init(color: .clear, location: 0.94)]
          : [.init(color: RColor.Wallet.white80, location: 0), .init(color: RColor.Wallet.white80, location: 1)],
        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
    .shadow(color: (isDark ? Color.clear : RColor.Wallet.black06), radius: 24, y: 4)
    .contentShape(RoundedRectangle(cornerRadius: 30))
    .onTapGesture(perform: onPress)
    .panModalSheet(item: $trade, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.7,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1,
                   avoidsKeyboard: true) { selected in
      PolymarketTradeSheet(market: selected.market, event: event, outcomeIndex: selected.index, tokenID: selected.market.tokenIDs[selected.index])
    }
    .task(id: "\(isActive):\(scenePhase):\(outcomes.map { $0.0.tokenIDs[$0.1] }.joined(separator: ","))") {
      guard isActive && scenePhase == .active else { return }
      await livePrices.poll(tokenIDs: outcomes.map { $0.0.tokenIDs[$0.1] }, includeBuy: false)
    }
    .task(id: event.id) {
      guard semanticAccent == nil else { return }
      let url = (event.image?.isEmpty == false ? event.image : event.icon).flatMap(URL.init(string:))
      eventColor = await PolymarketRedeemImageColor.card(url: url)
    }
  }
}

private struct DiscoverMarketRow: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var liveTokens = LiveTokenStore.shared
  private var quote: LiveTokenStore.Quote? { liveTokens.quote(for: "\(token.address):\(token.chainId)") }
  @State private var chartPoints: [DiscoverChartPoint]?
  let token: DiscoverMarketToken
  let isActive: Bool
  @State private var accent = Color.clear
  private var livePrice: Double {
    guard let quote, let date = quote.updatedAt,
          floor(date.timeIntervalSince1970) >= token.priceUpdatedAt else { return token.price }
    return quote.value ?? token.price
  }
  private var liveChange: Double { quote?.dayChange ?? token.change }
  private var points: [DiscoverChartPoint] { chartPoints ?? token.points }
  private var changeColor: Color {
    liveChange > 0 ? RColor.positive : liveChange < 0 ? RColor.negative : RColor.labelTertiary
  }
  private var chartColor: Color {
    token.change > 0 ? RColor.positive : token.change < 0 ? RColor.negative : RColor.Wallet.white50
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
          RText(AmountFormatting.marketCurrency(livePrice, currency: currency), .sub15, weight: .bold, token: .labelSecondary)
          RText(liveChange >= 0 ? "􀄨" : "􀄩", RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .heavy), color: changeColor)
            .frame(width: 12, height: 8)
          RText(String(format: "%.2f%%", abs(liveChange)), .sub15, weight: .bold, color: changeColor)
        }
      }
      Spacer(minLength: 0)
      ZStack {
        // src/features/charts/line/compact/CompactLineChartRenderer.ts:197-208.
        DiscoverSparkline(points: points, filled: true)
          .fill(LinearGradient(colors: [chartColor.reinterpretedAsSRGB().opacity(0.35), chartColor.reinterpretedAsSRGB().opacity(0)],
                               startPoint: .top, endPoint: .bottom))
        DiscoverSparkline(points: points)
          .stroke(chartColor.reinterpretedAsSRGB(), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
      }
      .frame(width: 64, height: 34).padding(.trailing, 4)
    }
    .padding(.leading, 12).padding(.trailing, 18).frame(height: 64)
    .background(LinearGradient(colors: [colorScheme == .dark ? accent.reinterpretedAsSRGB().opacity(0.16) : RColor.Wallet.discoverTint.reinterpretedAsSRGB().opacity(0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
    .background(colorScheme == .dark ? RColor.Wallet.discoverSurface.opacity(0.4) : RColor.Wallet.white92)
    .clipShape(RoundedRectangle(cornerRadius: 24))
    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder((colorScheme == .dark ? RColor.Wallet.white05 : RColor.Wallet.white80), lineWidth: colorScheme == .dark ? 1 : 2))
    .task(id: "\(token.id)-\(currencyCode)-\(colorScheme)") {
      let color = await discoverTokenAccent(token, currency: currencyCode, isDark: colorScheme == .dark)
      if !Task.isCancelled { accent = color }
    }
    .liveTokenSubscription(tokenId: "\(token.address):\(token.chainId)", route: .discover)
    .modifier(DiscoverTokenPolling(token: token, currency: currencyCode, scenePhase: scenePhase, isActive: isActive, chartPoints: $chartPoints))
  }
}

// useTokenMarketDisplay.ts:45-49 passes only the address, not the placement icon or colors.
// useColorForAsset.ts:21-24,42-52 looks up that bare address in the external-token
// mainnet cache before falling back to its deterministic address color.
private func discoverTokenAccent(_ token: DiscoverMarketToken, currency: String, isDark: Bool) async -> Color {
  let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { name symbol decimals iconUrl colors { primary fallback } networks transferable type price { value relativeChange24h } } }"
  let cached = ExternalTokenCache.cached(address: token.address.lowercased(), chainID: 1, currency: currency, query: query)
  let colors = cached?["colors"] as? [String: Any]
  let asset = WalletAsset(token: token.address, chainId: token.chainId, chainName: nil,
                          symbol: token.symbol, name: token.name, decimals: token.decimals,
                          iconURL: (cached?["iconUrl"] as? String).flatMap(URL.init(string:)),
                          primaryColor: colors?["primary"] as? String)
  return await AssetColor.color(for: asset, fallbackColor: colors?["fallback"] as? String, isDark: isDark)
}

@MainActor private enum DiscoverChartCache {
  private struct Entry {
    let points: [DiscoverChartPoint]
    let fetchedAt: Date
  }
  private static var entries: [String: Entry] = [:]
  private static var pending: [String: Task<[DiscoverChartPoint]?, Never>] = [:]

  static func load(key: String, fetch: @escaping @MainActor () async -> [DiscoverChartPoint]?) async -> [DiscoverChartPoint]? {
    let now = Date()
    entries = entries.filter { now.timeIntervalSince($0.value.fetchedAt) < 300 }
    if let entry = entries[key], now.timeIntervalSince(entry.fetchedAt) < 120 { return entry.points }
    if let task = pending[key] { return await task.value }
    let task = Task { await fetch() }
    pending[key] = task
    let points = await task.value
    pending[key] = nil
    if let points { entries[key] = Entry(points: points, fetchedAt: Date()) }
    return points
  }
}

private struct DiscoverTokenPolling: ViewModifier {
  let token: DiscoverMarketToken
  let currency: String
  let scenePhase: ScenePhase
  let isActive: Bool
  @Binding var chartPoints: [DiscoverChartPoint]?

  func body(content: Content) -> some View {
    content
      .onChange(of: "\(token.id)-\(currency)") { _, _ in chartPoints = nil }
      .task(id: "\(token.id)-\(currency)-\(scenePhase)-\(isActive)") {
        guard isActive && scenePhase == .active else { return }
        let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { priceCharts { day { points } } } }"
        while !Task.isCancelled {
          let key = "token:\(token.address.lowercased()):\(token.chainId):\(currency)"
          if let points = await DiscoverChartCache.load(key: key, fetch: {
            guard let result = try? await ExternalTokenCache.fetch(address: token.address, chainID: token.chainId, currency: currency, query: query),
                  let charts = result["priceCharts"] as? [String: Any],
                  let day = charts["day"] as? [String: Any],
                  let rawPoints = day["points"] as? [[Double]] else { return nil }
            return DiscoverChartPoint.tokenPoints(rawPoints)
          }), !Task.isCancelled, chartPoints != points { chartPoints = points }
          do { try await Task.sleep(for: .seconds(120)) } catch { return }
        }
      }
  }
}

private final class DiscoverSparklineKey: NSObject {
  let points: [DiscoverChartPoint]
  let rect: CGRect
  let filled: Bool

  init(points: [DiscoverChartPoint], rect: CGRect, filled: Bool) {
    self.points = points
    self.rect = rect
    self.filled = filled
  }

  override var hash: Int {
    var hasher = Hasher()
    hasher.combine(points)
    hasher.combine(rect.origin.x)
    hasher.combine(rect.origin.y)
    hasher.combine(rect.width)
    hasher.combine(rect.height)
    hasher.combine(filled)
    return hasher.finalize()
  }

  override func isEqual(_ object: Any?) -> Bool {
    guard let other = object as? DiscoverSparklineKey else { return false }
    return points == other.points && rect == other.rect && filled == other.filled
  }
}

private final class DiscoverSparklinePath {
  let path: Path
  init(_ path: Path) { self.path = path }
}

private struct DiscoverSparkline: Shape {
  let points: [DiscoverChartPoint]
  var filled = false
  private static let cache: NSCache<DiscoverSparklineKey, DiscoverSparklinePath> = {
    let cache = NSCache<DiscoverSparklineKey, DiscoverSparklinePath>()
    cache.countLimit = 512
    return cache
  }()
  func path(in rect: CGRect) -> Path {
    let key = DiscoverSparklineKey(points: points, rect: rect, filled: filled)
    if let cached = Self.cache.object(forKey: key) { return cached.path }
    guard points.count > 1, let low = points.map(\.price).min(), let high = points.map(\.price).max() else { return Path() }
    let range = high - low
    let padding = range == 0 ? max(abs(high) * 0.02, Double.ulpOfOne) : range * 0.08
    let minPrice = low - padding
    let priceRange = range + padding * 2
    let timeRange = points.last!.time - points[0].time
    let projected = points.map { point in
      CGPoint(x: rect.minX + rect.width * CGFloat(timeRange == 0 ? 0 : (point.time - points[0].time) / timeRange),
              y: rect.minY + 2.25 + (rect.height - 4.5) * (1 - CGFloat((point.price - minPrice) / priceRange)))
    }
    var path = Path()
    path.move(to: projected[0])
    if projected.count == 2 {
      path.addLine(to: projected[1])
    } else {
      // LineSmoothingAlgorithms.ts:110-121,140-169,191-215,566-657: Makima Hermite curves.
      let slopes = zip(projected, projected.dropFirst()).map { a, b in
        abs(b.x - a.x) < 1e-12 ? CGFloat.zero : (b.y - a.y) / (b.x - a.x)
      }
      let extended = [slopes[0], slopes[0]] + slopes + [slopes.last!, slopes.last!]
      var derivatives = projected.indices.map { index -> CGFloat in
        let a = extended[index], b = extended[index + 1], c = extended[index + 2], d = extended[index + 3]
        let w1 = abs(d - c) + abs(d + c) / 2
        let w2 = abs(b - a) + abs(b + a) / 2
        return abs(w1 + w2) < 1e-12 ? (b + c) / 2 : (w1 * b + w2 * c) / (w1 + w2)
      }
      for (index, slope) in [(0, slopes[0]), (projected.count - 1, slopes.last!)] {
        if abs(slope) < 1e-12 || derivatives[index] * slope < 0 { derivatives[index] = 0 }
        else if abs(derivatives[index]) > 3 * abs(slope) { derivatives[index] = 3 * slope }
      }
      for index in 0..<(projected.count - 1) {
        let a = projected[index], b = projected[index + 1], dx = (b.x - a.x) / 3
        path.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y + derivatives[index] * dx),
                      control2: CGPoint(x: b.x - dx, y: b.y - derivatives[index + 1] * dx))
      }
    }
    if filled {
      path.addLine(to: CGPoint(x: projected.last!.x, y: rect.maxY))
      path.addLine(to: CGPoint(x: projected[0].x, y: rect.maxY))
      path.closeSubpath()
    }
    Self.cache.setObject(DiscoverSparklinePath(path), forKey: key)
    return path
  }
}

struct DiscoverSearchResults: View {
  let store: DiscoverStore
  let query: String
  let onSelect: (DiscoverToken) -> Void
  @State private var unverifiedToken: DiscoverToken?
  @State private var showingUnverified = false
  @State private var safeBottom: CGFloat = 0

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
      .background(DiscoverSearchSwipeCancellation())
    }
    .scrollIndicators(.visible)
    // DiscoverSearch.tsx:132 dismisses as soon as the user drags the results.
    .scrollDismissesKeyboard(.immediately)
    }
    }
    .background {
      GeometryReader { geometry in
        Color.clear
          .onAppear { safeBottom = max(geometry.safeAreaInsets.bottom, UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.bottom ?? 0) }
          .onChange(of: geometry.safeAreaInsets.bottom) { _, value in
            safeBottom = max(value, UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.bottom ?? 0)
          }
      }
    }
    .panModalSheet(isPresented: $showingUnverified, onDismiss: {
      unverifiedToken = nil
    }, longFormHeight: .fixed(552 + safeBottom), showsHandle: true, handleStyle: .slackBlur) {
      if let token = unverifiedToken {
        ExplainSheet(content: .unverified(symbol: token.symbol, explorerURL: store.networks[token.chainId]?.defaultExplorer?.url.flatMap {
          URL(string: $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + token.address)
        }), onContinue: { onSelect(token) })
      }
    }
  }

  @ViewBuilder private func section(_ title: String, id: String, tokens: [DiscoverToken]) -> some View {
    if !tokens.isEmpty {
      let label = RText(title, .sub15, weight: .heavy,
                        color: id == "favorites" ? RColor.Legacy.yellowFavorite : RColor.Wallet.discoverGrey)
        .frame(maxWidth: .infinity, alignment: .leading)
      Group {
        if id == "verified" {
          label.overlay {
            LinearGradient(stops: [.init(color: RColor.Wallet.discoverGradientBlue.reinterpretedAsSRGB(), location: 0),
                                   .init(color: RColor.Wallet.discoverGradientPink.reinterpretedAsSRGB(), location: 0.2867132868),
                                   .init(color: RColor.Wallet.discoverGradientOrange.reinterpretedAsSRGB(), location: 1)],
                           startPoint: .leading, endPoint: .trailing).mask(label)
              .padding(.vertical, -8) // TokenToBuyList.tsx:283-285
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
              // FastCurrencySelectionRow.tsx:56-67,95-97; exchangeAssetRowContextMenuProps.ts:77-86.
              NativeContextMenu(
                title: "\(token.name) (\(token.symbol))",
                primaryAction: true,
                actions: {
                  var actions: [UIMenuElement] = []
                  if let network = store.networks[token.chainId], let base = network.defaultExplorer?.url,
                     let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/token/" + token.address) {
                    actions.append(UIAction(title: L.t("exchange.coin_row.view_on", ["blockExplorerName": network.defaultExplorer?.label ?? "Explorer"]), image: UIImage(systemName: "link")) { _ in
                      UIApplication.shared.open(url)
                    })
                  }
                  let copy = UIAction(title: L.t("wallet.action.copy_contract_address"), image: UIImage(systemName: "doc.on.doc")) { _ in
                    UIPasteboard.general.string = token.address
                  }
                  copy.discoverabilityTitle = DelegationAddressFormat.display(token.address)
                  actions.append(copy)
                  return actions
                }
              ) {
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

private struct DiscoverSearchSwipeCancellation: UIViewRepresentable {
  func makeUIView(context: Context) -> Probe { Probe() }
  func updateUIView(_ view: Probe, context: Context) { view.attach() }

  final class Probe: UIView, UIGestureRecognizerDelegate {
    private weak var scrollView: UIScrollView?
    private lazy var pan: UIPanGestureRecognizer = {
      let recognizer = UIPanGestureRecognizer()
      recognizer.delegate = self
      recognizer.cancelsTouchesInView = true
      return recognizer
    }()

    override func didMoveToWindow() {
      super.didMoveToWindow()
      attach()
    }

    func attach() {
      var ancestor = superview
      while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
      let next = window == nil ? nil : ancestor as? UIScrollView
      guard next !== scrollView else { return }
      scrollView?.removeGestureRecognizer(pan)
      scrollView = next
      next?.addGestureRecognizer(pan)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      let velocity = pan.velocity(in: scrollView)
      return abs(velocity.x) > abs(velocity.y)
    }
  }
}

private struct DiscoverTokenCard: View {
  let token: DiscoverMarketToken
  let tile: Bool
  var flexible = false
  let isActive: Bool
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var liveTokens = LiveTokenStore.shared
  private var quote: LiveTokenStore.Quote? { liveTokens.quote(for: "\(token.address):\(token.chainId)") }
  @State private var chartPoints: [DiscoverChartPoint]?
  @State private var accent = Color.clear

  private var livePrice: Double { quote?.value ?? token.price }
  private var liveChange: Double { quote?.dayChange ?? token.change }
  private var points: [DiscoverChartPoint] { chartPoints ?? token.points }

  private var changeColor: Color {
    liveChange > 0 ? RColor.positive : liveChange < 0 ? RColor.negative : RColor.labelTertiary
  }
  private var price: String {
    AmountFormatting.marketCurrency(livePrice, currency: currency)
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
            // src/features/charts/line/compact/CompactLineChartRenderer.ts:197-208.
            DiscoverSparkline(points: points, filled: true)
              .fill(LinearGradient(colors: [changeColor.reinterpretedAsSRGB().opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
            DiscoverSparkline(points: points)
              .stroke(changeColor.reinterpretedAsSRGB(), style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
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
        .background(RoundedRectangle(cornerRadius: 24).fill(colorScheme == .dark ? RColor.Wallet.discoverSurface.opacity(0.4) : RColor.Wallet.white92))
        .overlay(RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(colorScheme == .dark ? 0.16 : 0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder((colorScheme == .dark ? RColor.Wallet.white05 : RColor.Wallet.white80), lineWidth: 5.0 / 3))
        .shadow(color: (colorScheme == .dark ? RColor.Wallet.black16 : RColor.Wallet.black06), radius: 24, y: 4)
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
        .background(Capsule().fill(colorScheme == .dark ? RColor.Wallet.discoverSurface.opacity(0.3) : .clear))
        .overlay(Capsule().fill(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(colorScheme == .dark ? 0.16 : 0.06), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)).allowsHitTesting(false))
        .overlay(Capsule().strokeBorder((colorScheme == .dark ? RColor.Wallet.white05 : RColor.Wallet.white80)))
      }
    }
    .task(id: "\(token.id)-\(currencyCode)-\(colorScheme)") {
      let color = await discoverTokenAccent(token, currency: currencyCode, isDark: colorScheme == .dark)
      if !Task.isCancelled { accent = color }
    }
    .liveTokenSubscription(tokenId: "\(token.address):\(token.chainId)", route: .discover)
    .modifier(DiscoverTokenPolling(token: token, currency: currencyCode, scenePhase: scenePhase, isActive: isActive, chartPoints: $chartPoints))
  }
}

private struct DiscoverPredictionEventCard: View {
  let event: PolymarketEvent
  let isActive: Bool
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices = PolymarketLivePrices()
  @State private var imageColor: PolymarketThemeColor?

  private var outcomes: [(String, Double, String?)] {
    let markets = (event.markets ?? []).filter {
      let resolution = $0.version == "v2" ? $0.resolutionStatus : (($0.version == nil || $0.version == "v1") && $0.umaResolutionStatus == "resolved" ? "resolved" : nil)
      return $0.active != false && $0.closed != true && resolution != "resolved" && resolution != "inactive"
    }
    guard let first = markets.first else { return [(L.t("predictions.outcomes.yes"), 0, nil)] }
    if markets.count == 1 || (first.sportsMarketType == "moneyline" && first.outcomeNames.first != "Yes" && first.outcomeNames.dropFirst().first != "No") {
      return Array(first.outcomeNames.prefix(2).enumerated()).map { index, name in
        (name, index < first.prices.count ? (Double(first.prices[index]) ?? 0) : 0,
         index < first.tokenIDs.count ? first.tokenIDs[index] : nil)
      }
    }
    func odds(_ market: PolymarketMarket) -> Double {
      market.lastTradePrice ?? ((market.bestAsk != nil && market.bestBid != nil)
        ? ((market.bestAsk ?? 0) + (market.bestBid ?? 0)) / 2 : 0)
    }
    let filtered = [0.05, 0.01].map { threshold in markets.filter { ($0.lastTradePrice ?? 0) >= threshold } }.first { $0.count >= 2 } ?? markets
    return filtered.prefix(2).map { ($0.groupItemTitle ?? $0.outcomeNames.first ?? $0.question, odds($0), $0.tokenIDs.first) }
  }

  var body: some View {
    let accent = (imageColor ?? PolymarketTeamColors.colorBySeed(event.id)).color(isDark: colorScheme == .dark)
    VStack(alignment: .leading, spacing: 0) {
      AsyncImage(url: (event.icon ?? event.image).flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { RColor.fill }
        .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 9)).padding(.bottom, 16)
      RText(event.title, .body17, weight: .heavy, numberOfLines: outcomes.count > 1 ? 3 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
      Spacer(minLength: 4)
      VStack(spacing: 0) {
        ForEach(Array(outcomes.enumerated()), id: \.offset) { index, outcome in
          if index > 0 { Rectangle().fill(accent.opacity(0.03)).frame(height: 1).padding(.leading, 10).padding(.trailing, 16) }
          HStack(spacing: 5) {
            let price = outcome.2.flatMap { livePrices.sell[$0] } ?? outcome.1
            RText("\(Int((price * 100).rounded()))%", .caption13, weight: .heavy, color: accent)
            RText(outcome.0, .caption13, weight: index == 0 ? .heavy : .bold, token: index == 0 ? .label : .labelSecondary, numberOfLines: 1)
            Spacer(minLength: 0)
          }.padding(.horizontal, 12).frame(height: 32)
        }
      }
      .background(LinearGradient(gradient: Gradient(stops: [.init(color: accent.reinterpretedAsSRGB().opacity(0.14), location: 0.06), .init(color: .clear, location: 1)]), startPoint: UnitPoint(x: -0.06, y: 0), endPoint: UnitPoint(x: 0.76, y: 0)), in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.16), .clear], startPoint: UnitPoint(x: -1, y: 0), endPoint: UnitPoint(x: 0.8, y: 0)), lineWidth: 2))
      .padding(.leading, -8).padding(.trailing, -16)
    }
    .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
    .frame(maxWidth: .infinity, minHeight: 224, maxHeight: 224, alignment: .topLeading)
    .background(colorScheme == .dark ? AnyShapeStyle(LinearGradient(colors: [accent.reinterpretedAsSRGB().opacity(0.24), .clear], startPoint: UnitPoint(x: -0.08, y: -0.08), endPoint: UnitPoint(x: 0.64, y: 0.68))) : AnyShapeStyle(RColor.Wallet.white89), in: RoundedRectangle(cornerRadius: 26))
    .overlay(RoundedRectangle(cornerRadius: 26).stroke(LinearGradient(colors: colorScheme == .dark ? [accent.reinterpretedAsSRGB().opacity(0.16), .clear] : [.white, .white], startPoint: UnitPoint(x: -0.08, y: -0.08), endPoint: UnitPoint(x: 0.64, y: 0.68)), lineWidth: 2))
    .task(id: event.id) {
      imageColor = await PolymarketRedeemImageColor.card(url: (event.image ?? event.icon).flatMap(URL.init(string:)))
    }
    .task(id: "\(isActive):\(scenePhase):\(outcomes.compactMap { $0.2 }.joined(separator: ","))") {
      guard isActive && scenePhase == .active else { return }
      await livePrices.poll(tokenIDs: outcomes.compactMap { $0.2 }, interval: .seconds(5), includeBuy: false)
    }
  }
}
