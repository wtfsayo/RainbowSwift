// Port of src/screens/expandedAssetSheet/ExpandedAssetSheet.tsx
// SheetContent: top 96, horizontal 24; name/logo gap 20; chart header gap 28,
// chart 286 (20 top + 234 plot + 32 bottom), timeframe gap 20; sections gap 28.
// Name: coin 44 with chain badge, gap 20, name 22 heavy. Balance: inset 16,
// radius 20, labels 15 bold, values 20 bold/heavy, icon 20, gaps 12/8.
// Footer: gradient 32, buy/sell or buy asset and send, height 48, horizontal 24, gap 12, bottom 12.
// Sections: balance → launchpad about → market stats → history → deferred about → details.
// Market rows: height 36, radius 14, alternating accent 3%, gap 4; descriptions gap 24.
// Chart source: src/hooks/charts/useChartInfo.ts, metadata priceChart (30s refresh).
import SwiftUI
import UIKit

struct ExpandedAssetSheet: View {
  let asset: WalletAsset
  let onSend: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL

  @State private var metadata: AssetSheetMetadata?
  @State private var marketOpen = true
  @State private var aboutOpen = true
  @State private var historyOpen = true
  @State private var historyExpanded = false
  @State private var historyTab = "all"
  @State private var statsExpanded = true
  @State private var descriptionExpanded = false
  @State private var interactions: [AssetInteraction] = []
  @State private var marketStats: [AssetMarketSummary] = []
  @State private var selectedMarketTimeframe: String?
  @State private var detailsOpen = true
  @State private var networkSupport: AssetNetworkSupport?
  @State private var showSendSheet = false
  @State private var swapPrefill: SwapPrefill?
  @State private var showSwapSheet = false
  @State private var airdrops = AirdropsStore()
  @State private var claimOpen = true
  @State private var selectedClaim: Airdrop?
  @State private var claimNetwork: BackendNetwork?
  @State private var holderLists = SpotHolderLists()
  @State private var holdersOpen = true
  @State private var holderTab = "holding"
  @State private var selectedPnl: SpotSelection?
  @State private var ownTrade: SpotTrade?
  @State private var accent: Color = RColor.Legacy.blueGreyDark50


  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        VStack(alignment: .leading, spacing: 20) {
          RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 44,
                          chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
          RText(asset.name, .heading22, weight: .heavy, color: accent, numberOfLines: 2)
          AssetChart(asset: asset, accent: accent) { price, change, inspecting, timeframe in
            AnyView(AssetCandlestickChart(asset: asset, accent: accent,
                                         displayedPrice: price, displayedChange: change,
                                         isInspecting: inspecting, timeframeLabel: timeframe))
          }
        }
        VStack(alignment: .leading, spacing: 28) {
          if isOwnedAsset { balance; separator }
          if let claimable { claimSection(claimable); separator }
          if hasLaunchpadDetails && !deferAbout { aboutSection; separator }
          marketSection
          separator
          if !holderLists.isEmpty { holdersSection; separator }
          if !interactions.isEmpty { historySection; separator }
          if hasLaunchpadDetails && deferAbout { aboutSection; separator }
          detailsSection
        }
      }
      .padding(.horizontal, 24)
      .padding(.top, 96)
      .padding(.bottom, 32)
    }
    .scrollIndicators(.hidden)
    .background((colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white).ignoresSafeArea())
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if showBuySell || showBuyAsset || showSend {
        VStack(spacing: 0) {
          LinearGradient(colors: [sheetBackground.opacity(0), sheetBackground], startPoint: .top, endPoint: .bottom)
            .frame(height: 32)
          HStack(spacing: 12) {
            if showBuySell {
              swapButton(L.t("button.buy"), input: false)
              swapButton(L.t("button.sell"), input: true)
            }
            if showSend {
              Button { showSendSheet = true } label: {
                RText("􀈟", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy),
                      color: RColor.surfacePrimary, align: .center)
                  .frame(width: 48, height: 48)
                  .background(accent, in: RoundedRectangle(cornerRadius: 16))
              }
              .buttonStyle(.pressAnimation())
              .accessibilityLabel(L.t("button.send"))
            }
            if showBuyAsset {
              swapButton(L.t("expanded_state.asset.buy_asset", ["assetSymbol": asset.symbol]), input: false)
            }
          }
          .padding(.horizontal, 24)
          .padding(.bottom, 12)
          .background(sheetBackground)
        }
      }
    }
    .sheet(isPresented: $showSendSheet) {
      SendSheet(prefill: SendPrefill(recipient: nil, assetAddress: asset.address, chainId: asset.chainId, amount: nil))
    }
    .sheet(item: $selectedClaim) { claim in
      ClaimAirdropSheet(airdrop: claim, network: claimNetwork) { airdrops.markClaimed(claim.id) }
    }
    .sheet(item: $selectedPnl) { selection in
      SpotPnlSheet(asset: asset, wallet: selection.address, initialTrade: selection.trade)
    }
    .fullScreenCover(isPresented: $showSwapSheet) {
      SwapScreen(prefill: swapPrefill)
    }
    .task(id: asset.id) {
      metadata = try? await AssetSheetAPI.metadata(asset: asset)
      if !asset.isNativeAsset, metadata?.type != nil, metadata?.type != "stablecoin", metadata?.type != "native" {
        if ExperimentalFlags.isOn(.topHolders) {
          holderLists = (try? await SpotData.holders(asset: asset)) ?? SpotHolderLists()
        }
        if ExperimentalFlags.isOn(.spotPnl), let address = model.account?.address {
          ownTrade = try? await SpotData.trade(asset: asset, wallet: address)
        }
      }
      networkSupport = try? await AssetSheetAPI.networkSupport(chainId: asset.chainId)
      marketStats = (try? await AssetSheetAPI.marketStats(asset: asset)) ?? []
      selectedMarketTimeframe = marketStats.last?.duration
      if let address = model.account?.address {
        interactions = (try? await AssetSheetAPI.interactions(asset: asset, account: address)) ?? []
      }
    }
    .task(id: asset.id) { accent = await AssetColor.color(for: asset) }
    .task(id: model.account?.address) {
      guard let address = model.account?.address else { return }
      guard let networks = try? await BackendNetworksClient().fetchNetworks() else { return }
      claimNetwork = networks.first { $0.id == asset.chainId }
      await airdrops.load(address: address, currency: NativeCurrency.selected.code, chainIDs: networks.map(\.id))
      while claimable == nil, airdrops.pagination?.next != nil, airdrops.error == nil {
        await airdrops.loadNextPage()
      }
    }
  }


  private var balance: some View {
    VStack(spacing: 12) {
      HStack {
        RText(L.t("expanded_state.asset.balance"), .sub15, weight: .bold, color: RColor.labelTertiary)
        Spacer()
        RText(L.t("expanded_state.asset.value"), .sub15, weight: .bold, color: RColor.labelTertiary)
      }
      HStack(spacing: 8) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 20)
        RText(asset.balanceDisplay, .title20, weight: .bold, color: accent, numberOfLines: 1)
        Spacer(minLength: 0)
        RText(asset.nativeDisplay, .title20, weight: .heavy, align: .trailing)
      }
      if let ownTrade, let address = model.account?.address,
         let pnl = SpotCalculation(trade: ownTrade, balance: asset.amount, price: Decimal(asset.priceUSD ?? 0)) {
        Button { selectedPnl = SpotSelection(address: address, trade: ownTrade) } label: {
          let amount = pnl.position?.amount ?? pnl.realized ?? 0
          RText(AmountFormatting.nativeDisplay(amount, currency: .usd), .caption13, weight: .bold,
                color: amount >= 0 ? RColor.positive : RColor.negative)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(accent.opacity(0.12), in: Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }
    .padding(16)
    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
  }

  private var sheetBackground: Color {
    colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white
  }

  private var showBuySell: Bool {
    RemoteConfigDefaults.swaggEnabled && networkSupport?.swapEnabled == true && networkSupport?.testnet == false && isOwnedAsset
  }

  private var showBuyAsset: Bool {
    RemoteConfigDefaults.swaggEnabled && networkSupport?.swapEnabled == true && !isOwnedAsset &&
      !(RemoteConfigDefaults.f2cEnabled && (model.userAssets?.isEmpty ?? true))
  }

  private var showSend: Bool {
    isOwnedAsset && metadata?.transferable != false
  }

  private func swapButton(_ title: String, input: Bool) -> some View {
    Button {
      swapPrefill = SwapPrefill(inputAsset: input ? asset : nil, outputAsset: input ? nil : asset)
      showSwapSheet = true
    } label: {
      RText(title, .body17, weight: .heavy, color: RColor.surfacePrimary, numberOfLines: 1, align: .center)
        .frame(maxWidth: .infinity).frame(height: 48)
        .background(accent, in: RoundedRectangle(cornerRadius: 16))
    }
    .buttonStyle(.pressAnimation())
  }

  private var claimable: Airdrop? {
    airdrops.airdrops.first {
      $0.claimable.network == asset.chainId &&
        $0.asset.assetCode.lowercased() == asset.address.lowercased()
    }
  }

  private func claimSection(_ item: Airdrop) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.claim.title"), isOpen: $claimOpen)
      if claimOpen {
        VStack(spacing: 12) {
          Button { selectedClaim = item } label: {
            HStack(spacing: 12) {
              RainbowCoinIcon(icon: item.asset.iconURL.flatMap(URL.init(string:)), symbol: item.asset.symbol, size: 40)
              VStack(alignment: .leading, spacing: 11) {
                RText(item.asset.symbol, .body17, weight: .bold, numberOfLines: 1)
                RText(item.asset.name, .caption13, weight: .bold, color: RColor.labelQuaternary, numberOfLines: 1)
              }
              Spacer(minLength: 0)
              RText(AmountFormatting.nativeDisplay(item.claimable.totalValue), .body17, weight: .bold)
                .padding(.horizontal, 8).frame(height: 28)
                .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(16)
            .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
          Button { selectedClaim = item } label: {
            RText(L.t("expanded_state.sections.claim.claim_button"), .body17, weight: .heavy, color: accent)
              .frame(maxWidth: .infinity).frame(height: 48)
              .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
          }.buttonStyle(.pressAnimation(scaleTo: 0.95))
        }
      }
    }
  }
  private var isOwnedAsset: Bool {
    model.userAssets?.contains(where: { $0.id == asset.id }) == true
  }

  private var separator: some View {
    Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
  }

  private var hasLaunchpadDetails: Bool {
    metadata?.launchpad?.creatorAddress != nil || metadata?.launchpad?.launchpad?.name != nil ||
      metadata?.launchpad?.launchpad?.platform != nil
  }

  private var deferAbout: Bool {
    metadata?.launchpad?.creatorAddress != nil && metadata?.launchpad?.launchpad?.name == nil &&
      metadata?.launchpad?.launchpad?.platform == nil
  }

  private var aboutSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.about.title"), isOpen: $aboutOpen)
      if aboutOpen, let launchpad = metadata?.launchpad {
        VStack(spacing: 4) {
          if let creator = launchpad.creatorAddress {
            infoRow(L.t("expanded_state.sections.about.created_by"), value: AccountProfile.abbreviateAddress(creator), highlighted: true)
          }
          if let name = launchpad.launchpad?.name {
            infoRow(L.t("expanded_state.sections.about.protocol"), value: name, highlighted: false)
          }
          if let platform = launchpad.launchpad?.platform {
            infoRow(L.t("expanded_state.sections.about.created_via"), value: platform, highlighted: true)
          }
        }
      }
    }
  }

  private var marketSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.market_stats.title"), isOpen: $marketOpen)
      if marketOpen {
        if !marketStats.isEmpty { marketCard }
        if let metadata {
          let creator = metadata.rainbowTokenDetails?.onchainData?.creatorAddress
          let candidates: [(String, String?)] = [
            ("market_cap", metadata.marketCap.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: true) }),
            ("volume_24_hours", metadata.volume1d.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: true) }),
            ("created", metadata.creationDate.flatMap(formattedCreationDate)),
            ("fully_diluted_valuation", metadata.fullyDilutedValuation.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: true) }),
            ("circulating_supply", metadata.circulatingSupply.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: false) }),
            ("max_supply", metadata.totalSupply.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: false) })
          ]
          let items = candidates.compactMap { key, value in value.map { (key, $0) } }
          let visibleCount = creator == nil ? 3 : 2
          if items.isEmpty {
            RText(L.t("expanded_state.asset.no_data_available"), .body17, weight: .heavy, color: RColor.labelTertiary, align: .center)
              .frame(maxWidth: .infinity).padding(.vertical, 24)
          } else {
            VStack(spacing: 4) {
              if let creator {
                infoRow(L.t("expanded_state.sections.about.created_by"), value: AccountProfile.abbreviateAddress(creator), highlighted: true)
              }
              ForEach(Array((statsExpanded ? items : Array(items.prefix(visibleCount))).enumerated()), id: \.offset) { index, item in
                infoRow(L.t("expanded_state.sections.market_stats.\(item.0)"), value: item.1,
                        highlighted: (index + (creator == nil ? 0 : 1)).isMultiple(of: 2))
              }
              if items.count > visibleCount {
                Button {
                  statsExpanded.toggle()
                } label: {
                  infoRow(L.t(statsExpanded ? "button.less" : "button.more"), value: "",
                          highlighted: ((statsExpanded ? items.count : visibleCount) + (creator == nil ? 0 : 1)).isMultiple(of: 2))
                }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
          }
        }
      }
    }
  }

  private func formattedStat(_ value: Double, currency: Bool) -> String {
    (currency ? NativeCurrency.selected.symbol : "") + AmountFormatting.significantDigits(Decimal(value))
  }

  private func formattedCreationDate(_ value: String) -> String? {
    guard let date = ISO8601DateFormatter().date(from: value) else { return nil }
    return date.formatted(.dateTime.month(.abbreviated).day().year().hour().minute())
  }

  private var marketCard: some View {
    VStack(spacing: 2) {
      HStack(spacing: 3) {
        ForEach(marketStats.indices, id: \.self) { index in
          let entry = marketStats[index]
          Button {
            selectedMarketTimeframe = entry.duration
          } label: {
            VStack(spacing: 4) {
              RText(entry.duration, .caption13, weight: .bold, color: accent)
              RText(AmountFormatting.percentChange(entry.stats?.priceChangePct?.value), .mini11, color: RColor.labelTertiary)
            }
            .frame(maxWidth: .infinity).frame(height: 42)
            .background(selectedMarketTimeframe == entry.duration ? accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        }
      }
      Rectangle().fill(accent.opacity(0.06)).frame(height: 1)
      if let stats = marketStats.first(where: { $0.duration == selectedMarketTimeframe })?.stats {
        HStack(alignment: .top, spacing: 16) {
          VStack(alignment: .leading, spacing: 16) {
            marketValue("transactions", stats.transactions)
            marketValue("volume", stats.volume, currency: true)
            marketValue("makers", stats.uniques)
          }
          Rectangle().fill(accent.opacity(0.06)).frame(width: 1)
          VStack(spacing: 16) {
            marketPair("buys", stats.buys, "sells", stats.sells)
            marketPair("bought", stats.buyVolume, "sold", stats.sellVolume, currency: true)
            marketPair("buyers", stats.buyers, "sellers", stats.sellers)
          }.frame(maxWidth: .infinity)
        }.padding(13).fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(3)
    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
  }

  private func marketValue(_ key: String, _ number: FlexibleNumber?, currency: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      RText(L.t("market_data.\(key)"), .caption13, color: RColor.labelTertiary)
      RText(number.map { (currency ? "$" : "") + AmountFormatting.significantDigits(Decimal($0.value)) } ?? "–", .sub15, weight: .bold)
    }
  }

  private func marketPair(_ left: String, _ leftValue: FlexibleNumber?, _ right: String, _ rightValue: FlexibleNumber?, currency: Bool = false) -> some View {
    HStack {
      marketValue(left, leftValue, currency: currency)
      Spacer(minLength: 4)
      marketValue(right, rightValue, currency: currency)
    }
  }
  private var holderTabs: [(String, [SpotHolder])] {
    [("holding", holderLists.holding), ("unrealized", holderLists.unrealized), ("realized", holderLists.realized)]
      .filter { !$0.1.isEmpty }
  }

  private var holdersSection: some View {
    let tabs = holderTabs
    let current = tabs.first(where: { $0.0 == holderTab }) ?? tabs[0]
    return VStack(alignment: .leading, spacing: 24) {
      sectionHeader("\(L.t("expanded_state.sections.top_holders.title_top")) \(L.t("expanded_state.sections.top_holders.title_holders"))", isOpen: $holdersOpen)
      if holdersOpen {
        VStack(spacing: 8) {
          if tabs.count > 1 {
            HStack(spacing: 3) {
              ForEach(tabs, id: \.0) { tab in
                Button { holderTab = tab.0 } label: {
                  RText(L.t("expanded_state.sections.top_holders.\(tab.0)"), .body17, weight: .heavy,
                        color: current.0 == tab.0 ? accent : RColor.labelSecondary, numberOfLines: 1, align: .center)
                    .frame(maxWidth: .infinity).frame(height: 28)
                    .background(current.0 == tab.0 ? accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 17))
                }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }.padding(3).frame(height: 36)
              .overlay(RoundedRectangle(cornerRadius: 22).stroke(accent.opacity(0.1), lineWidth: 1))
          }
          VStack(spacing: 0) {
            ForEach(Array(current.1.enumerated()), id: \.element.id) { index, holder in
              if index > 0 { Rectangle().fill(RColor.separatorSecondary).frame(height: 1).padding(.leading, 40) }
              Button { selectedPnl = SpotSelection(address: holder.address, trade: holder.trade) } label: {
                HStack(spacing: 0) {
                  RText(String(index + 1), .heading22, weight: .semibold, color: accent).frame(width: 40, alignment: .leading)
                  Text(AccountProfile.addressHashedEmoji(holder.address)).frame(width: 32, height: 32)
                    .background(RColor.avatarPalette[AccountProfile.addressHashedColorIndex(holder.address)], in: Circle())
                  VStack(alignment: .leading, spacing: 10) {
                    RText(AccountProfile.abbreviateAddress(holder.address, truncationLength: 4, firstSectionLength: 6), .body17, weight: .semibold, numberOfLines: 1)
                    if current.0 == "holding", let percentage = holder.percentage {
                      RText("\(percentage < Decimal(string: "0.01")! ? "<0.01%" : String(format: "%.2f%%", NSDecimalNumber(decimal: percentage).doubleValue)) \(L.t("expanded_state.sections.top_holders.of_supply"))", .caption13, weight: .semibold, color: RColor.labelQuaternary)
                    } else if let subtitle = holder.subtitle {
                      RText("\(L.t("spot_pnl_sheet.avg_entry")) \(subtitle)", .caption13, weight: .semibold, color: RColor.labelQuaternary)
                    }
                  }.padding(.leading, 12)
                  Spacer(minLength: 4)
                  VStack(alignment: .trailing, spacing: 10) {
                    RText(AmountFormatting.nativeDisplay(holder.value, currency: .usd), .body17, weight: .semibold)
                    if current.0 != "holding", let percentage = holder.percentage {
                      RText(AmountFormatting.percentChange(NSDecimalNumber(decimal: percentage).doubleValue), .sub15, weight: .bold, color: holder.value >= 0 ? RColor.positive : RColor.negative)
                    }
                  }
                }.frame(height: 58).contentShape(Rectangle())
              }.buttonStyle(.pressAnimation(scaleTo: 0.98))
            }
          }
        }
      }
    }
  }


  private var historySection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.history.title"), isOpen: $historyOpen)
      if historyOpen {
        if interactions.contains(where: { $0.label == "bought" }) && interactions.contains(where: { $0.label == "sold" }) {
          HStack(spacing: 4) {
            ForEach(["all", "buys", "sells"], id: \.self) { tab in
              Button {
                historyTab = tab
                historyExpanded = false
              } label: {
                RText(L.t("expanded_state.sections.history.tabs.\(tab)"), .caption13, weight: .bold,
                      color: historyTab == tab ? accent : RColor.labelTertiary)
                  .frame(maxWidth: .infinity).frame(height: 36)
                  .background(historyTab == tab ? accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
        }
        VStack(spacing: 24) {
          ForEach(Array((historyExpanded ? filteredInteractions : Array(filteredInteractions.prefix(4))).enumerated()), id: \.offset) { _, item in
            Button {
              if let value = item.explorerURL, let url = URL(string: value) { openURL(url) }
            } label: {
              VStack(spacing: 11) {
                HStack {
                  HStack(spacing: 5) {
                    RText(item.icon, .mini11, weight: .bold, color: item.direction == "IN" ? accent : RColor.labelTertiary)
                    RText(L.t("expanded_state.sections.history.\(item.label)"), .caption13, weight: .semibold, color: item.direction == "IN" ? accent : RColor.labelTertiary)
                  }
                  Spacer()
                  if let timestamp = item.interactedAt?.value {
                    RText(Date(timeIntervalSince1970: timestamp).formatted(.dateTime.month(.abbreviated).day()), .caption13, color: RColor.labelTertiary)
                  }
                }
                HStack {
                  let amount = AmountFormatting.decimalAmount(raw: item.amount ?? "0", decimals: asset.decimals)
                  RText((item.direction == "IN" ? "+" : "−") + AmountFormatting.balanceDisplay(amount, decimals: asset.decimals, symbol: asset.symbol), .body17, color: RColor.labelSecondary)
                  Spacer()
                  if let price = item.price?.value {
                    RText(AmountFormatting.nativeDisplay(amount * Decimal(price)), .body17, color: RColor.labelSecondary)
                  }
                }
              }
            }.buttonStyle(.pressAnimation(scaleTo: 0.94))
          }
          if filteredInteractions.count > 4 {
            Button(L.t(historyExpanded ? "expanded_state.sections.history.less" : "expanded_state.sections.history.more")) {
              historyExpanded.toggle()
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }
        }
      }
    }
  }
  private var filteredInteractions: [AssetInteraction] {
    switch historyTab {
    case "buys": interactions.filter { $0.label == "bought" }
    case "sells": interactions.filter { $0.label == "sold" }
    default: interactions
    }
  }


  private var detailsSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.details.title"), isOpen: $detailsOpen)
      if detailsOpen {
        VStack(alignment: .leading, spacing: 40) {
          VStack(spacing: 4) {
            ForEach(Array(detailLinks.enumerated()), id: \.offset) { index, item in
              Button {
                openURL(item.url)
              } label: {
                infoRow(L.t("expanded_state.asset.social.\(item.key)"), value: item.value, highlighted: index.isMultiple(of: 2))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
            if let network = asset.chainName, !network.isEmpty {
              infoRow(L.t("network_selector.network"), value: network, highlighted: detailLinks.count.isMultiple(of: 2))
            }
            if !asset.isNativeAsset {
              Button {
                UIPasteboard.general.string = asset.address
              } label: {
                infoRow(L.t("expanded_state.asset.menu.copy_contract_address"), value: AccountProfile.abbreviateAddress(asset.address), highlighted: !detailLinks.count.isMultiple(of: 2))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
          if let description = metadata?.description, !description.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
              RText(L.t("expanded_state.sections.about.what_is", ["assetName": asset.name]), .title20, weight: .bold, color: RColor.labelSecondary)
              RText(descriptionExpanded ? description : truncatedDescription(description), RainbowType(size: 17, lineHeight: 25.5, tracking: 0, weight: .medium), color: RColor.labelTertiary)
              if !descriptionExpanded && truncatedDescription(description) != description {
                Button(L.t("button.more")) { descriptionExpanded = true }
                  .buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
          }
        }
      }
    }
  }

  private var detailLinks: [(key: String, value: String, url: URL)] {
    let links = metadata?.links
    let homepage = links?.homepage?.url ?? (metadata?.rainbow == true ? links?.rainbow?.url : nil)
    let candidates: [(String, String?)] = [
      ("website", homepage), ("twitter", links?.twitter?.url), ("farcaster", links?.farcaster?.url),
      ("telegram", links?.telegram?.url), ("other", links?.other?.url)
    ]
    var result = candidates.compactMap { key, raw -> (key: String, value: String, url: URL)? in
      guard let raw, let url = URL(string: raw), ["https", "http"].contains(url.scheme?.lowercased() ?? "") else { return nil }
      let value = ["twitter", "farcaster"].contains(key) ? "@\(url.lastPathComponent)" : (url.host ?? raw)
      return (key, value, url)
    }
    if var components = URLComponents(string: "https://x.com/search") {
      components.queryItems = [URLQueryItem(name: "q", value: "$\(asset.symbol)")]
      if let url = components.url { result.append(("search_on_twitter", "", url)) }
    }
    return result
  }

  private func truncatedDescription(_ text: String) -> String {
    let paragraphs = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    guard let first = paragraphs.first else { return text }
    let section = first.count > 100 ? first : paragraphs.prefix(2).joined(separator: "\n\n")
    let sentences = text.components(separatedBy: ".").prefix(4).joined(separator: ".") + "."
    let shorter = sentences.count < section.count ? sentences : section
    return Double(text.count) < Double(shorter.count) * 1.5 ? text : shorter
  }

  private func infoRow(_ title: String, value: String, highlighted: Bool) -> some View {
    HStack(spacing: 12) {
      RText(title, .body17, weight: .semibold, color: accent, numberOfLines: 1)
      Spacer(minLength: 0)
      RText(value, .body17, weight: .semibold, color: RColor.labelTertiary, numberOfLines: 1, align: .trailing)
    }
    .padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
    .background(highlighted ? accent.opacity(colorScheme == .dark ? 0.03 : 0.025) : .clear, in: RoundedRectangle(cornerRadius: 14))
  }

  private func sectionHeader(_ title: String, isOpen: Binding<Bool>) -> some View {
    Button { isOpen.wrappedValue.toggle() } label: {
      HStack {
        RText(title, .body17, weight: .heavy)
        Spacer()
        Image(systemName: isOpen.wrappedValue ? "chevron.up" : "chevron.down")
          .font(.system(size: 13, weight: .bold)).foregroundStyle(RColor.labelTertiary)
      }.contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func stat(_ title: String, value: Double, currency: Bool, highlighted: Bool) -> some View {
    infoRow(title, value: (currency ? NativeCurrency.selected.symbol : "") + AmountFormatting.significantDigits(Decimal(value)), highlighted: highlighted)
  }
}
private struct SpotSelection: Identifiable {
  let address: String
  let trade: SpotTrade?
  var id: String { address }
}



private struct AssetSheetMetadata: Decodable {
  let description: String?
  struct RainbowTokenDetails: Decodable {
    struct OnchainData: Decodable { let creatorAddress: String? }
    let onchainData: OnchainData?
  }
  let creationDate: String?
  let type: String?
  let rainbowTokenDetails: RainbowTokenDetails?
  let transferable: Bool?
  let marketCap: FlexibleNumber?
  let volume1d: FlexibleNumber?
  let fullyDilutedValuation: FlexibleNumber?
  let circulatingSupply: FlexibleNumber?
  let totalSupply: FlexibleNumber?
  let links: AssetLinks?
  let rainbow: Bool?
  let launchpad: AssetLaunchpad?
}

private struct AssetLinks: Decodable {
  struct Link: Decodable { let url: String? }
  let homepage: Link?
  let rainbow: Link?
  let twitter: Link?
  let farcaster: Link?
  let telegram: Link?
  let other: Link?
}

private struct AssetLaunchpad: Decodable {
  struct Platform: Decodable { let name: String?; let platform: String? }
  let creatorAddress: String?
  let launchpad: Platform?
}

private struct AssetInteraction: Decodable {
  let interactedAt: FlexibleNumber?
  let direction: String?
  let type: String?
  let amount: String?
  let price: FlexibleNumber?
  let explorerURL: String?

  var label: String {
    switch type?.lowercased() {
    case "bought": "bought"
    case "sold": "sold"
    case "received": "received"
    case "sent": "sent"
    default: "unknown"
    }
  }

  var icon: String {
    switch label {
    case "bought": "􁾯"
    case "sold": "􁾫"
    case "received": "􀄩"
    case "sent": "􀈟"
    default: ""
    }
  }
}

private struct AssetMarketSummary: Decodable {
  struct Values: Decodable {
    let transactions: FlexibleNumber?
    let volume: FlexibleNumber?
    let uniques: FlexibleNumber?
    let buys: FlexibleNumber?
    let sells: FlexibleNumber?
    let buyVolume: FlexibleNumber?
    let sellVolume: FlexibleNumber?
    let buyers: FlexibleNumber?
    let sellers: FlexibleNumber?
    let priceChangePct: FlexibleNumber?
  }
  let duration: String
  let stats: Values?
}

private struct FlexibleNumber: Decodable {
  let value: Double
  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let number = try? container.decode(Double.self) { value = number }
    else if let number = Double(try container.decode(String.self)) { value = number }
    else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid number") }
  }
}

private struct AssetNetworkSupport: Decodable {
  struct Services: Decodable {
    struct Swap: Decodable { let enabled: Bool }
    let swap: Swap
  }
  let id: LossyInt
  let testnet: Bool
  let enabledServices: Services
  var swapEnabled: Bool { enabledServices.swap.enabled }
}

private enum AssetSheetAPI {
  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }
  static func networkSupport(chainId: Int) async throws -> AssetNetworkSupport? {
    struct Response: Decodable {
      struct Payload: Decodable { let networks: [AssetNetworkSupport] }
      let data: Payload?
    }
    guard let url = URL(string: Env.metadataBaseURL + "/v1/graph") else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query getNetworks($device: Device!, $includeTestnets: Boolean!) { networks(device: $device, includeTestnets: $includeTestnets) { id testnet enabledServices { swap { enabled } } } }",
      "variables": ["device": "APP", "includeTestnets": true]
    ])
    let response: Response = try await decodeSuccessfulResponse(request)
    return response.data?.networks.first { $0.id.value == chainId }
  }


  static func metadata(asset: WalletAsset) async throws -> AssetSheetMetadata? {
    let query = "query tokenMetadata($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { description creationDate transferable type marketCap volume1d fullyDilutedValuation circulatingSupply totalSupply rainbow rainbowTokenDetails { onchainData { creatorAddress } } links { homepage { url } rainbow { url } twitter { url } farcaster { url } telegram { url } other { url } } launchpad { creatorAddress launchpad { name platform } } } }"
    let response: Envelope<AssetSheetMetadata> = try await request(query: query, operation: "tokenMetadata", asset: asset)
    return response.data?.token
  }

  static func marketStats(asset: WalletAsset) async throws -> [AssetMarketSummary] {
    struct Response: Decodable {
      struct Payload: Decodable {
        struct Stats: Decodable { let summary: [AssetMarketSummary?]? }
        let stats: Stats?
      }
      let data: Payload?
    }
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query marketStats($chainID: Int!, $address: String!) { stats(chainID: $chainID, address: $address) { summary { duration stats { transactions buys sells volume buyVolume sellVolume uniques buyers sellers priceChangePct } } } }",
      "operationName": "marketStats",
      "variables": ["chainID": asset.chainId, "address": asset.address]
    ])
    let response: Response = try await decodeSuccessfulResponse(request)
    return response.data?.stats?.summary?.compactMap { entry in
      guard let entry, ["5m", "5min", "1h", "1hr", "4h", "4hr", "24h", "24hr"].contains(entry.duration) else { return nil }
      return entry
    } ?? []
  }

  static func interactions(asset: WalletAsset, account: String) async throws -> [AssetInteraction] {
    struct Response: Decodable {
      struct Payload: Decodable { let tokenInteractions: [AssetInteraction?]? }
      let data: Payload?
    }
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query interactionsWithToken($chainID: Int!, $address: String!, $tokenAddress: String!, $currency: String) { tokenInteractions(chainID: $chainID, address: $address, tokenAddress: $tokenAddress, currency: $currency) { interactedAt direction type amount price explorerURL } }",
      "operationName": "interactionsWithToken",
      "variables": ["chainID": asset.chainId, "address": account, "tokenAddress": asset.address, "currency": NativeCurrency.selected.code]
    ])
    let response: Response = try await decodeSuccessfulResponse(request)
    return response.data?.tokenInteractions?.compactMap { $0 } ?? []
  }

  private static func request<T: Decodable>(query: String, operation: String, asset: WalletAsset) async throws -> T {
    guard let url = URL(string: Env.metadataGraphQLURL) else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": query, "operationName": operation,
      "variables": ["address": asset.address, "chainId": asset.chainId, "currency": NativeCurrency.selected.code]
    ])
    return try await decodeSuccessfulResponse(request)
  }
}
private enum CandleResolution: String, CaseIterable {
  case minute = "RESOLUTION_1_MIN", fiveMinutes = "RESOLUTION_5_MIN", fifteenMinutes = "RESOLUTION_15_MIN"
  case hour = "RESOLUTION_60_MIN", fourHours = "RESOLUTION_4_HR", twelveHours = "RESOLUTION_12_HR"
  case day = "RESOLUTION_1_DAY", week = "RESOLUTION_7_DAY"
  var label: String {
    switch self {
    case .minute: "1M"
    case .fiveMinutes: "5M"
    case .fifteenMinutes: "15M"
    case .hour: "1H"
    case .fourHours: "4H"
    case .twelveHours: "12H"
    case .day: "1D"
    case .week: "1W"
    }
  }
}
private struct CandleResponse: Decodable {
  struct Payload: Decodable { let c, h, l, o, t, v: [String] }
  struct Result: Decodable { let payload: Payload }
  struct Metadata: Decodable { let count: Int }
  let result: Result
  let metadata: Metadata
  var count: Int { metadata.count }
  var bars: [ChartCandle] {
    let p = result.payload
    let length = [p.c.count, p.h.count, p.l.count, p.o.count, p.t.count, p.v.count].min() ?? 0
    let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let standard = ISO8601DateFormatter()
    return (0..<length).compactMap { index in
      guard let date = fractional.date(from: p.t[index]) ?? standard.date(from: p.t[index]),
            let open = Double(p.o[index]), let high = Double(p.h[index]), let low = Double(p.l[index]),
            let close = Double(p.c[index]), let volume = Double(p.v[index]),
            [open, high, low, close, volume].allSatisfy(\.isFinite) else { return nil }
      return ChartCandle(date: date, open: open, high: high, low: low, close: close, volume: volume)
    }.sorted { $0.date < $1.date }
  }
}

private struct AssetCandlestickChart: View {
  let asset: WalletAsset
  @Environment(\.colorScheme) private var colorScheme
  let accent: Color
  @Binding var displayedPrice: Double?
  @Binding var displayedChange: Double?
  @Binding var isInspecting: Bool
  @Binding var timeframeLabel: String
  @State private var resolution: CandleResolution = .hour
  @State private var candles: [ChartCandle] = []
  @State private var loading = true
  @State private var failed = false
  @State private var historyFailed = false
  @State private var refreshFailed = false
  @State private var hasHistory = true
  @State private var loadingHistory = false
  @State private var retry = 0

  var body: some View {
    VStack(spacing: 0) {
      CandlestickChart(candles: candles, symbol: asset.symbol, accent: accent,
                       background: colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white,
                       loading: loading, failed: failed, historyFailed: historyFailed,
                       refreshFailed: refreshFailed, onRetry: { retry += 1 },
                       onLoadHistory: { Task { await loadHistory() } },
                       displayedPrice: $displayedPrice, displayedChange: $displayedChange,
                       isInspecting: $isInspecting, timeframeLabel: $timeframeLabel)
        .id(resolution)
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 4) {
          ForEach(CandleResolution.allCases, id: \.self) { item in
            Button { resolution = item } label: {
              Text(item.label).font(.system(size: 13, weight: .bold))
                .foregroundStyle(item == resolution ? accent : accent.opacity(0.5))
                .frame(minWidth: 44, minHeight: 44)
                .background(item == resolution ? accent.opacity(0.12) : .clear, in: Capsule())
            }
            .accessibilityAddTraits(item == resolution ? .isSelected : [])
          }
        }
      }
    }
    .onChange(of: resolution, initial: true) { _, value in timeframeLabel = value.label }
    .task(id: "\(asset.id):\(resolution.rawValue):\(retry):\(NativeCurrency.selected.code)") {
      let requested = resolution
      loading = true; failed = false; candles = []; hasHistory = true
      historyFailed = false; refreshFailed = false
      do {
        let response = try await fetch(requested, count: 200)
        guard !Task.isCancelled, requested == resolution else { return }
        candles = response.bars
        hasHistory = response.count >= 200
        loading = false
      } catch {
        guard !Task.isCancelled, requested == resolution else { return }
        loading = false; failed = true
      }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(5)) } catch { break }
        do {
          let response = try await fetch(requested, count: 200)
          guard !Task.isCancelled, requested == resolution else { return }
          merge(response.bars)
          refreshFailed = false
          if !candles.isEmpty { failed = false; loading = false }
        } catch {
          guard !Task.isCancelled, requested == resolution else { return }
          refreshFailed = true
        }
      }
    }
  }

  @MainActor private func loadHistory() async {
    guard !loadingHistory, hasHistory, let first = candles.first, candles.count < 5000 else { return }
    loadingHistory = true
    defer { loadingHistory = false }
    let requested = resolution
    do {
      let response = try await fetch(requested, count: 500, start: first.date.timeIntervalSince1970)
      guard requested == resolution else { return }
      let previous = candles.first?.date
      merge(response.bars)
      historyFailed = false
      hasHistory = response.count >= 500 && candles.first?.date != previous
    } catch {
      if requested == resolution { historyFailed = true }
    }
  }

  private func merge(_ incoming: [ChartCandle]) {
    var byDate = Dictionary(candles.map { ($0.date, $0) }, uniquingKeysWith: { _, new in new })
    for candle in incoming { byDate[candle.date] = candle }
    candles = byDate.values.sorted { $0.date < $1.date }
  }

  private func fetch(_ resolution: CandleResolution, count: Int, start: TimeInterval? = nil) async throws -> CandleResponse {
    var query = [URLQueryItem(name: "currency", value: NativeCurrency.selected.code.lowercased()),
                 URLQueryItem(name: "requested_candles", value: String(count)),
                 URLQueryItem(name: "resolution", value: resolution.rawValue),
                 URLQueryItem(name: "token_id", value: "\(asset.address):\(asset.chainId)")]
    if let start { query.append(URLQueryItem(name: "start_time", value: String(Int(start)))) }
    return try await PlatformClient().get("/tokens/charts/GetCandleChart", query: query)
  }
}
