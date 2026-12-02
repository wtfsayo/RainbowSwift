// Port of src/screens/expandedAssetSheet/ExpandedAssetSheet.tsx
// Chart source: src/hooks/charts/useChartInfo.ts, metadata priceChart (30s refresh).
// RN: CollapsibleSectionBase.tsx:89-130; marketSection/MarketStatsCard.tsx:24-119,144-165;
// marketSection/AssetInfoList.tsx:138-192,254-286; HistorySection.tsx:63-119;
// DetailsSection.tsx:37-104,191-282.
// RN: SheetFooter.tsx:33-44,96.
import SwiftUI
import UIKit

struct ExpandedAssetSheet: View {
  private let initialAsset: WalletAsset
  var hideClaimSection = false
  let onSend: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.panModalDismiss) private var dismissAsset
  @Environment(AppModel.self) private var model
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.openURL) private var openURL
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }

  @State private var metadata: AssetSheetMetadata?
  @State private var metadataLoading = true
  @State private var holdersLoading = false
  @State private var conversionStore = CurrencyConversionStore.shared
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
  @State private var networks = BackendNetworksStore.shared
  @State private var showSendSheet = false
  @State private var showWalletError = false
  @State private var restoreAfterError = false
  @State private var showRestore = false
  @State private var backupAfterRestore = false
  @State private var showBackupPrompt = false
  @State private var swapSelection: AssetSwapSelection?
  @State private var airdrops = AirdropsStore()
  @State private var claimOpen = true
  @State private var selectedClaim: Airdrop?
  @State private var claimNetwork: BackendNetwork?
  @State private var holderLists = SpotHolderLists()
  @State private var holdersOpen = true
  @State private var holderTab = "holding"
  @State private var selectedPnl: SpotSelection?
  @State private var ownTrade: SpotTrade?
  @State private var liveTokens = LiveTokenStore.shared
  private var quote: LiveTokenStore.Quote? { liveTokens.quote(for: "\(initialAsset.address):\(initialAsset.chainId)") }
  @State private var balancePositions = PositionsStore()
  @State private var externalToken: (key: String, base: WalletAsset, fields: [String: Any], asset: WalletAsset)?
  @State private var accent: Color = RColor.Legacy.blueGreyDark
  @State private var coinPreferences = CoinListPreferences.shared
  @State private var inspectedCandlePrice: Double?

  init(asset: WalletAsset, hideClaimSection: Bool = false, onSend: @escaping () -> Void) {
    initialAsset = asset
    self.hideClaimSection = hideClaimSection
    self.onSend = onSend
  }

  private var usdToNativeRate: Decimal { conversionStore.rate(for: NativeCurrency.selected.code) ?? 1 }

  private var asset: WalletAsset {
    let currency = NativeCurrency.selected.code
    guard let externalToken, externalToken.key == "\(initialAsset.id)|\(currency)",
          externalToken.base == initialAsset else { return initialAsset }
    return externalToken.asset
  }


  var body: some View {
    PanModalScrollView {
      VStack(alignment: .leading, spacing: 32) {
        VStack(alignment: .leading, spacing: 20) {
          HStack {
            if let icon = asset.iconURL, metadata?.rainbow == true || ExperimentalFlags.isOn(.rainbowCoinEffect) {
              RainbowCoinEffect(color: accent, imageURL: icon, size: 44)
            } else {
              RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 44,
                              chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
            }
            Spacer()
            assetMenu
          }
          RText(asset.name, .heading22, weight: .heavy, color: accent, numberOfLines: 2)
            .shadow(color: colorScheme == .dark ? accent.opacity(0.24) : .clear, radius: 12)
            .accessibilityIdentifier("chart-header-\(asset.name)")
          AssetChart(asset: asset, accent: accent) { price, change, inspecting, timeframe, snapSignal in
            AnyView(AssetCandlestickChart(asset: asset, accent: accent,
                                         displayedPrice: price, displayedChange: change,
                                         isInspecting: inspecting, timeframeLabel: timeframe,
                                         inspectedPrice: $inspectedCandlePrice, snapSignal: snapSignal))
          }
        }
        VStack(alignment: .leading, spacing: 28) {
          if isOwnedAsset { balance; separator }
          else if let ownTrade, let address = model.account?.address,
                  let pnl = SpotCalculation(trade: ownTrade, balance: 0, price: 0),
                  let amount = pnl.realized {
            pnlPill(address: address, trade: ownTrade, amount: amount * usdToNativeRate, percentage: pnl.realizedPercentage, realized: true)
          }
          if !hideClaimSection, let claimable { claimSection(claimable); separator }
          if hasLaunchpadDetails && !deferAbout { aboutSection; separator }
          marketSection
          separator
          if holdersLoading || !holderLists.isEmpty { holdersSection; separator }
          if !interactions.isEmpty { historySection; separator }
          if hasLaunchpadDetails && deferAbout { aboutSection; separator }
          detailsSection
        }
      }
      .rainbowAccentColor(accent)
      .padding(.horizontal, 24)
      .padding(.top, 96)
      .padding(.bottom, 32)
    }
    .scrollIndicators(.hidden) // ExpandedAssetSheet.tsx:34 hides the vertical indicator.
    .background((colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white).ignoresSafeArea())
    .overlay(alignment: .top) {
      let safeTop = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
        .map(\.safeAreaInsets.top).max() ?? 0
      VStack(spacing: 0) {
        VStack {
          Spacer(minLength: 0)
          Capsule()
            .fill(colorScheme == .dark ? RColor.Wallet.white30 : RColor.Wallet.black30)
            .frame(width: 36, height: 5)
        }
        .frame(height: safeTop + 12)
        .frame(maxWidth: .infinity)
        .background(sheetBackground)
        LinearGradient(colors: [sheetBackground, sheetBackground.opacity(0)], startPoint: .top, endPoint: .bottom)
          .frame(height: 32)
      }
      .allowsHitTesting(false)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      let owned = accountAsset != nil
      let network = networkSupport
      let swapEnabled = remoteConfig.bool("swagg_enabled") && network?.enabledServices?.swap?.enabled == true
      let showBuyEth = remoteConfig.bool("f2c_enabled") && UserAssetsStore.chainsWithBalance(assets: model.assetStore.userAssets ?? [], positions: balancePositions.positions).isEmpty
      let showBuySell = swapEnabled && network?.testnet != true && owned
      let showBuyAsset = swapEnabled && !owned && !showBuyEth
      // SheetFooter.tsx:42 requires an explicitly transferable owned asset.
      let showSend = owned && asset.transferable == true
      if showBuySell || showBuyAsset || showBuyEth || showSend {
        VStack(spacing: 0) {
          LinearGradient(colors: [sheetBackground.opacity(0), sheetBackground], startPoint: .top, endPoint: .bottom)
            .frame(height: 32)
          HStack(spacing: 12) {
            if showBuySell {
              swapButton(L.t("button.buy"), input: false)
              swapButton(L.t("button.sell"), input: true)
            }
            if showSend {
              Button {
                guard router.allowsWalletAction(inSheet: true) else { return }
                showSendSheet = true
              } label: {
                RText("􀈟", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy),
                      token: .label, align: .center)
                  .frame(width: 48, height: 48)
                  .background(accent, in: Capsule())
              }
              .buttonStyle(.pressAnimation(scaleTo: 0.9))
              .accessibilityLabel(L.t("button.send"))
            }
            if showBuyEth {
              Button {
                // BuyActionButton.tsx:24-36 routes damaged wallets to the error sheet.
                guard router.allowsWalletAction(inSheet: true) else { return }
                if let account = model.account, WalletService.shared.isDamaged(account) {
                  showWalletError = true
                } else {
                  router.presentBuy()
                }
              } label: {
                // BuyActionButton.tsx:47-48 wraps the card glyph above the clipped label in a narrow column.
                Color.clear
                  .frame(maxWidth: .infinity).frame(height: 48)
                  .overlay {
                    GeometryReader { geometry in
                      ViewThatFits(in: .horizontal) {
                        RText("􀍰 \(router.isCashEnabled ? L.t("cash.add_cash") : L.t("button.buy_eth"))", .title20, weight: .heavy, token: .label, numberOfLines: 1)
                          .fixedSize(horizontal: true, vertical: false)
                        VStack(spacing: 0) {
                          RText("􀍰", .title20, weight: .heavy, token: .label, numberOfLines: 1)
                            .frame(height: 22)
                          RText(router.isCashEnabled ? L.t("cash.add_cash") : L.t("button.buy_eth"), .title20, weight: .heavy, token: .label, numberOfLines: 1)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(width: max(0, geometry.size.width - 28), height: 22, alignment: .leading)
                            // BuyActionButton.tsx:47-49 preserves label glyph overhangs.
                            .padding(.vertical, 8)
                            .clipShape(Rectangle())
                            .padding(.vertical, -8)
                        }
                      }
                      .frame(width: max(0, geometry.size.width - 16), height: geometry.size.height)
                      .frame(width: geometry.size.width)
                    }
                  }
                  .background(accent, in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.9))
            }
            if showBuyAsset {
              swapButton(L.t("expanded_state.asset.buy_asset", ["assetSymbol": asset.symbol]), input: false)
            }
          }
          .rainbowColorMode(RAccentColor(accent).contrastWithWhite < (colorScheme == .dark ? 2.6 : 2) ? .light : .dark)
          .padding(.horizontal, 24)
          .padding(.bottom, bottomInset + 12)
          .background(sheetBackground)
        }
      }
    }
    .rainbowSheet(isPresented: $showSendSheet) {
      SendSheet(prefill: SendPrefill(recipient: nil, assetAddress: asset.address, chainId: asset.chainId, amount: nil))
    }
    .panModalSheet(isPresented: $showWalletError, onDismiss: {
      if restoreAfterError {
        restoreAfterError = false
        showRestore = true
      }
    }, longFormHeight: .fixed(370 + bottomInset), background: RColor.surfaceSecondaryElevated,
       showsHandle: true, handleStyle: .sheet, interactWithScrollView: false) {
      WalletErrorSheet(onRestore: { restoreAfterError = true })
    }
    .panModalSheet(isPresented: $showRestore, onDismiss: {
      if backupAfterRestore {
        backupAfterRestore = false
        showBackupPrompt = true
      }
    }, showsHandle: false, avoidsKeyboard: false) {
      ImportOrWatchWalletSheet(type: .import) { completion in
        backupAfterRestore = completion == .backupCloud
        showRestore = false
      }
    }
    .panModalSheet(isPresented: $showBackupPrompt, onDismiss: {
      BackupsStore.recordPromptDismissal()
    }, longFormHeight: .fixed(424), background: RColor.surfaceSecondaryElevated,
       showsHandle: true, handleStyle: .sheet, interactWithScrollView: false) {
      BackupPrompt(variant: .cloud) { showBackupPrompt = false }
    }
    .panModalSheet(item: $selectedClaim, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.8,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { claim in
      ClaimAirdropSheet(airdrop: claim, network: claimNetwork) { airdrops.markClaimed(claim.id) }
    }
    .panModalSheet(item: $selectedPnl, topOffset: 0, cornerRadius: 0, backdropOpacity: 0.7,
                   background: .clear, showsHandle: false, transitionDuration: 0.3, springDamping: 1) { selection in
      SpotPnlSheet(asset: asset, wallet: selection.address, initialTrade: selection.trade, marketCap: metadata?.marketCap?.value)
    }
    .panModalSheet(item: $swapSelection, longFormHeight: .full, topOffset: 0, cornerRadius: 0,
                   backdropOpacity: 0.9, background: .clear, showsHandle: false,
                   transitionDuration: 0.3, springDamping: 1, avoidsKeyboard: false) { selection in
      SwapScreen(prefill: selection.prefill, onSubmitted: dismissAsset)
    }
    .watchingModeAlert(inSheet: true)
    .onChange(of: initialAsset) { _, base in
      guard let token = externalToken, token.key == "\(base.id)|\(currencyCode)" else { return }
      externalToken = (token.key, base, token.fields, base.mergingExternalToken(token.fields, currency: currencyCode))
    }
    .task(id: "\(asset.id)|\(NativeCurrency.selected.code)") {
      metadata = nil
      metadataLoading = true
      let result = try? await AssetSheetAPI.metadata(asset: asset)
      guard !Task.isCancelled else { return }
      metadata = result
      metadataLoading = false
    }
    .task(id: "\(asset.id)|\(NativeCurrency.selected.code)") {
      let result = (try? await AssetSheetAPI.marketStats(asset: asset)) ?? []
      guard !Task.isCancelled else { return }
      marketStats = result
      selectedMarketTimeframe = marketStats.last?.duration
    }
    .task(id: "\(asset.id)|\(model.account?.address ?? "")|\(NativeCurrency.selected.code)") {
      interactions = []
      if let address = model.account?.address {
        interactions = AssetSheetAPI.cachedInteractions(asset: asset, account: address) ?? []
        if let refreshed = try? await AssetSheetAPI.interactions(asset: asset, account: address), !Task.isCancelled { interactions = refreshed }
      }
    }
    .task(id: "\(asset.id)|\(currencyCode)|\(metadata?.type ?? "")|\(remoteConfig.bool("top_holders_enabled"))|\(ExperimentalFlags.isOn(.topHolders))|\(String(describing: remoteConfig.value("top_holders_wallet_filter")))") {
      holderLists = SpotHolderLists()
      holdersLoading = false
      guard !asset.isNativeAsset, let type = metadata?.type, type != "stablecoin", type != "native",
            remoteConfig.bool("top_holders_enabled") || ExperimentalFlags.isOn(.topHolders) else { return }
      holdersLoading = true
      let lists = (try? await SpotData.holders(asset: asset, filter: remoteConfig.value("top_holders_wallet_filter"), currency: currency)) ?? SpotHolderLists()
      guard !Task.isCancelled else { return }
      holderLists = lists
      holdersLoading = false
    }
    .task(id: "\(asset.id)|\(metadata?.type ?? "")|\(model.account?.address ?? "")|\(remoteConfig.bool("spot_pnl_enabled"))|\(ExperimentalFlags.isOn(.spotPnl))") {
      ownTrade = nil
      guard !asset.isNativeAsset, let type = metadata?.type, type != "stablecoin", type != "native",
            remoteConfig.bool("spot_pnl_enabled") || ExperimentalFlags.isOn(.spotPnl),
            let address = model.account?.address else { return }
      let trade = try? await SpotData.trade(asset: asset, wallet: address)
      guard !Task.isCancelled else { return }
      ownTrade = trade
    }
    .task(id: "\(model.account?.address ?? "")|\(NativeCurrency.selected.code)") {
      guard let address = model.account?.address else { return }
      let currency = NativeCurrency.selected.code
      balancePositions.restore(address: address, currency: currency)
      guard let chains = try? await WalletSummaryClient().supportedChains(), !Task.isCancelled else { return }
      await balancePositions.load(address: address, currency: currency, chainIds: chains.positions)
    }
    .task(id: "\(initialAsset.id)|\(currencyCode)|\(scenePhase)") {
      guard scenePhase == .active else { return }
      let currency = NativeCurrency.selected.code
      let key = "\(initialAsset.id)|\(currency)"
      let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { name symbol decimals iconUrl colors { primary fallback } networks transferable type price { value relativeChange24h } } }"
      if let token = ExternalTokenCache.cached(address: initialAsset.address, chainID: initialAsset.chainId, currency: currency, query: query) {
        externalToken = (key, initialAsset, token, initialAsset.mergingExternalToken(token, currency: currency))
      }
      while !Task.isCancelled {
        if let token = try? await ExternalTokenCache.fetch(address: initialAsset.address, chainID: initialAsset.chainId, currency: currency, query: query), !Task.isCancelled {
          externalToken = (key, initialAsset, token, initialAsset.mergingExternalToken(token, currency: currency))
        }
        // RN ExpandedAssetSheetContext.tsx:140-142 refreshes token metadata every 30 seconds.
        do { try await Task.sleep(for: .seconds(30)) } catch { return }
      }
    }
    .task(id: asset.chainId) {
      _ = try? await BackendNetworksClient().fetchNetworks()
    }
    .liveTokenSubscription(tokenId: "\(asset.address):\(asset.chainId)", route: .expandedAsset)
    .task(id: "\(asset.id)|\(asset.iconURL?.absoluteString ?? "")|\(asset.primaryColor ?? "")|\(colorScheme)") {
      let color = await expandedAssetColor(asset, isDark: colorScheme == .dark)
      if !Task.isCancelled { accent = color }
    }
    .task(id: model.account?.address) {
      guard let address = model.account?.address else { return }
      guard let networks = try? await BackendNetworksClient().fetchNetworks(), !Task.isCancelled else { return }
      claimNetwork = networks.first { $0.id == asset.chainId }
      await airdrops.load(address: address, currency: NativeCurrency.selected.code, chainIDs: networks.map(\.id))
      while !Task.isCancelled, claimable == nil, airdrops.pagination?.next != nil, airdrops.error == nil {
        await airdrops.loadNextPage()
      }
    }
    .task(id: NativeCurrency.selected.code) {
      await conversionStore.refresh(currency: NativeCurrency.selected.code)
    }
  }

  private var assetMenu: some View {
    Menu {
      if !asset.isNativeAsset {
        if let explorer = claimNetwork?.defaultExplorer,
           let base = explorer.tokenURL,
           let url = URL(string: base + asset.address) {
          Link(destination: url) {
            Label(L.t("expanded_state.asset.menu.view_on", ["blockExplorerName": explorer.label ?? ""]), systemImage: "network")
          }
        }
        Button {
          UIPasteboard.general.string = asset.address
        } label: {
          Label {
            VStack(alignment: .leading) {
              Text(L.t("expanded_state.asset.menu.copy_contract_address"))
              Text("\(asset.address.prefix(6))...\(asset.address.suffix(4))")
            }
          } icon: {
            Image(systemName: "square.on.square")
          }
        }
      }
      // AssetContextMenu.tsx:82-89,141-147 always offers Share using the chain label.
      ShareLink(item: metadata?.links?.rainbow?.url ?? "https://rainbow.me/token/\((networks.networks.first { $0.id == asset.chainId }?.label ?? String(asset.chainId)).lowercased())/\(asset.address)") {
        Label(L.t("expanded_state.asset.menu.share"), systemImage: "square.and.arrow.up")
      }
      Button {
        coinPreferences.toggleHidden(asset.id)
      } label: {
        Label(L.t(coinPreferences.hidden.contains(asset.id) ? "expanded_state.asset.menu.unhide" : "expanded_state.asset.menu.hide"), systemImage: "eye.slash")
      }
      Button {
        coinPreferences.togglePin(asset.id)
      } label: {
        Label(L.t(coinPreferences.pinned.contains(asset.id) ? "expanded_state.asset.menu.unpin" : "expanded_state.asset.menu.pin"), systemImage: "pin")
      }
    } label: {
      RText("􀍠", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy), color: accent, align: .center)
        .frame(width: 44, height: 44)
        .background(accent.opacity(0.06), in: Circle())
        .overlay(Circle().stroke(accent.opacity(0.06), lineWidth: 1))
    }
    .accessibilityLabel(L.t("button.more"))
  }


  private func pnlPill(address: String, trade: SpotTrade, amount: Decimal, percentage: Decimal?, realized: Bool) -> some View {
    let display = pnlAmountDisplay(abs(amount))
    let flat = display == pnlAmountDisplay(0)
    let color = flat ? RColor.labelSecondary : (amount < 0 ? RColor.negative : RColor.positive)
    let label = realized ? (amount < 0 && !flat ? "realized_loss" : "realized_profit") : (amount < 0 && !flat ? "loss" : "profit")
    return Button { selectedPnl = SpotSelection(address: address, trade: trade) } label: {
      HStack(spacing: 10) {
        HStack(spacing: 6) {
          RText(L.t("expanded_state.asset.spot_pnl.\(label)"), .sub15, weight: .bold, token: .labelTertiary)
          HStack(spacing: 8) {
            HStack(spacing: 3) {
              if !flat { RText(amount < 0 ? "-" : "+", .sub15, weight: .bold, color: color) }
              RText(display, .sub15, weight: .bold, color: color)
            }
            if let percentage {
              HStack(spacing: 3) {
                if !flat { RText(amount < 0 ? "􀄩" : "􀄨", .mini11, weight: .heavy, color: color) }
                RText(pnlPercentageDisplay(percentage), .sub15, weight: .bold, color: color)
              }
            }
          }
        }
        RText("􀆊", .mini11, weight: .heavy, token: .labelQuaternary)
      }
      .padding(.leading, 16).padding(.trailing, 10).frame(height: 38)
      .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
      .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
      .frame(maxWidth: .infinity)
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.94))
  }

  private func pnlCompact(_ value: Decimal) -> String {
    let tiers: [(Decimal, String)] = [(1_000, "K"), (1_000_000, "M"), (1_000_000_000, "B"), (1_000_000_000_000, "T")]
    var tier = 0
    while tier < tiers.count - 1 && AmountFormatting.round(value / tiers[tier].0, places: 1) >= 1000 { tier += 1 }
    return AmountFormatting.grouped(AmountFormatting.round(value / tiers[tier].0, places: 1), fractionDigits: 1) + tiers[tier].1
  }

  private func pnlAmountDisplay(_ magnitude: Decimal) -> String {
    let currency = NativeCurrency.selected
    if AmountFormatting.round(magnitude, places: 0) >= 100_000 {
      let value = pnlCompact(magnitude)
      return currency.code == "RUB" ? "\(value) \(currency.symbol)" : "\(currency.symbol)\(value)"
    }
    let minorUnit = 1 / pow(Decimal(10), currency.decimals)
    let value: String
    if magnitude < minorUnit {
      value = AmountFormatting.significantDecimals(magnitude, decimals: currency.decimals)
    } else {
      let rounded = AmountFormatting.round(magnitude, places: currency.decimals)
      if currency.decimals > 2 || rounded < 1 {
        value = AmountFormatting.significantDecimals(rounded, decimals: currency.decimals)
      } else {
        value = AmountFormatting.grouped(AmountFormatting.round(magnitude, places: 0), fractionDigits: 0)
      }
    }
    return currency.code == "RUB" ? "\(value) \(currency.symbol)" : currency.symbol + value
  }

  private func pnlPercentageDisplay(_ value: Decimal) -> String {
    let magnitude = abs(value)
    if magnitude == 0 { return "0%" }
    if magnitude < 1 { return "<1%" }
    if AmountFormatting.round(magnitude, places: 0) >= 1000 { return "\(pnlCompact(magnitude))%" }
    return "\(AmountFormatting.grouped(AmountFormatting.round(magnitude, places: 0), fractionDigits: 0))%"
  }

  private var balance: some View {
    let ownedAsset = accountAsset ?? asset
    let livePrice = quote.flatMap { Decimal(string: $0.price) }
    let fallbackPrice = ownedAsset.nativePrice ?? 0
    let fallbackTime = ownedAsset.priceChangedAt.flatMap {
      Double($0) ?? ISO8601DateFormatter().date(from: $0)?.timeIntervalSince1970
        ?? ISO8601DateFormatter.fractional.date(from: $0)?.timeIntervalSince1970
    } ?? 0
    let quoteTime = quote?.updatedAt
    let pnlPrice = quoteTime.map { $0.timeIntervalSince1970 >= fallbackTime } == true
      && livePrice.map { !$0.isNaN && $0 >= 0 } == true ? livePrice : nil
    let price = inspectedCandlePrice.map { Decimal($0) } ?? pnlPrice ?? fallbackPrice
    let uncapped = ownedAsset.amount * price
    let cap = quote?.reliability?.metadata?.liquidityCap.flatMap { Decimal(string: $0) }
    let capped = cap.map { uncapped > $0 } ?? false
    return VStack(spacing: 12) {
    VStack(spacing: 12) {
      HStack {
        RText(L.t("expanded_state.asset.balance"), .sub15, weight: .bold, token: .labelTertiary)
        Spacer()
        RText(L.t("expanded_state.asset.value"), .sub15, weight: .bold, token: .labelTertiary)
      }
      HStack(spacing: 8) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, color: accent, size: 20)
        RText(ownedAsset.balanceDisplay, .title20, weight: .bold, color: accent, numberOfLines: 1)
        Spacer(minLength: 0)
        AnimatedNumber(value: AmountFormatting.nativeDisplay(cap.map { min(uncapped, $0) } ?? uncapped, currency: currency),
                       type: .title20, weight: .heavy, tabularNumbers: true,
                       easingMaskColor: sheetBackground.interpolated(to: accent, t: 0.06))
      }
    }
    .padding(16)
    .background(accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(accent.opacity(0.06), lineWidth: 1))
    .overlay(alignment: .bottom) {
      if capped {
        HStack(spacing: 2) {
          RText(L.t("expanded_state.asset.liquidity_cap_disclaimer.value_lower_than"), .caption13, weight: .bold, token: .labelTertiary)
          RText(AmountFormatting.nativeDisplay(uncapped, currency: currency), .caption13, weight: .heavy, token: .labelTertiary)
          RText(L.t("expanded_state.asset.liquidity_cap_disclaimer.due_to_low_liquidity"), .caption13, weight: .bold, token: .labelTertiary)
        }
        .offset(y: 32)
      }
    }
    .padding(.bottom, capped ? 32 : 0)
    if let ownTrade, let address = model.account?.address,
       let pnl = SpotCalculation(trade: ownTrade, balance: ownedAsset.amount, price: (pnlPrice ?? fallbackPrice) / usdToNativeRate) {
      if let position = pnl.position {
        pnlPill(address: address, trade: ownTrade, amount: position.amount * usdToNativeRate, percentage: position.percentage, realized: false)
      } else if let amount = pnl.realized {
        pnlPill(address: address, trade: ownTrade, amount: amount * usdToNativeRate, percentage: pnl.realizedPercentage, realized: true)
      }
    }
    }
  }

  private var sheetBackground: Color {
    colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white
  }

  private var networkSupport: BackendNetwork? {
    networks.networks.first { $0.id == asset.chainId }
  }


  private func swapButton(_ title: String, input: Bool) -> some View {
    Button {
      guard router.allowsWalletAction(inSheet: true) else { return }
      // SwapActionButton.tsx:89-142 selects the native output for sells.
      let userAssets = model.assetStore.userAssets ?? []
      let nativeAddress = networkSupport?.nativeAsset?.address.lowercased()
      func isNative(_ candidate: WalletAsset) -> Bool {
        candidate.isNativeAsset || candidate.address.lowercased() == "eth" ||
          (nativeAddress != nil && candidate.address.lowercased() == nativeAddress)
      }
      if input {
        let native = networkSupport?.nativeAsset
        let output: WalletAsset? = native.flatMap { native in
          guard !isNative(asset) else { return nil }
          return userAssets.first { $0.chainId == asset.chainId && isNative($0) }
            ?? WalletAsset(token: native.address, chainId: asset.chainId, chainName: networkSupport?.name,
                           symbol: native.symbol, name: native.name, decimals: native.decimals,
                           iconURL: native.iconURL.flatMap(URL.init(string:)), primaryColor: nil, isNativeAsset: true)
        }
        swapSelection = AssetSwapSelection(prefill: SwapPrefill(inputAsset: accountAsset ?? asset, outputAsset: output))
      } else {
        // SwapActionButton.tsx:130-142 chooses the first different same-chain user asset.
        let source = userAssets.first {
          $0.chainId == asset.chainId &&
            !($0.address.lowercased() == asset.address.lowercased() || (isNative($0) && isNative(asset)))
        }
        swapSelection = AssetSwapSelection(prefill: SwapPrefill(inputAsset: source, outputAsset: asset))
      }
    } label: {
      // SwapActionButton.tsx:158-171 and SheetActionButton.tsx:63-64,83 use a padded, single-line 20pt pill.
      RText(title, .title20, weight: .heavy, token: .label, numberOfLines: 1, align: .center)
        .padding(.horizontal, 19)
        .frame(maxWidth: .infinity).frame(height: 48)
        .background(accent, in: Capsule())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityIdentifier(input ? "sell-action-button" : "buy-action-button")
  }

  private var claimable: Airdrop? {
    airdrops.airdrops.first {
      $0.claimable.network == asset.chainId &&
        $0.asset.assetCode.lowercased() == asset.address.lowercased()
    }
  }

  private func claimSection(_ item: Airdrop) -> some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.claim.title"), icon: "􀑉", isOpen: $claimOpen)
      if claimOpen {
        VStack(spacing: 12) {
          Button { selectedClaim = item } label: {
            HStack(spacing: 12) {
              RainbowCoinIcon(icon: item.asset.iconURL.flatMap(URL.init(string:)), symbol: item.asset.symbol, size: 40)
              VStack(alignment: .leading, spacing: 11) {
                RText(item.asset.symbol, .body17, weight: .bold, numberOfLines: 1)
                RText(item.asset.name, .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
              }
              Spacer(minLength: 0)
              RText(AmountFormatting.nativeDisplay(item.claimable.totalValue, currency: currency), .body17, weight: .bold)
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
  private var accountAsset: WalletAsset? {
    model.assetStore.userAssets?.first { $0.id == asset.id }
  }

  private var isOwnedAsset: Bool { accountAsset != nil }

  private var separator: some View {
    Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
  }

  // AboutSection.tsx:95-102 treats empty metadata strings as absent.
  private var hasLaunchpadDetails: Bool {
    metadata?.launchpad?.creatorAddress?.isEmpty == false || metadata?.launchpad?.launchpad?.name?.isEmpty == false ||
      metadata?.launchpad?.launchpad?.platform?.isEmpty == false
  }

  private var deferAbout: Bool {
    metadata?.launchpad?.creatorAddress?.isEmpty == false && metadata?.launchpad?.launchpad?.name?.isEmpty != false &&
      metadata?.launchpad?.launchpad?.platform?.isEmpty != false
  }

  private var aboutSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.about.title"), icon: "􀅴", isOpen: $aboutOpen)
      if aboutOpen, let launchpad = metadata?.launchpad {
        VStack(spacing: 4) {
          if let creator = launchpad.creatorAddress, !creator.isEmpty {
            creatorRow(creator, label: L.t("expanded_state.sections.about.created_by"), icon: "􀉭", highlighted: true)
          }
          if let name = launchpad.launchpad?.name, !name.isEmpty {
            infoRow(L.t("expanded_state.sections.about.protocol"), value: name, highlighted: false,
                    icon: "􀐞", neutralTitle: true, valueIconURL: launchpad.launchpad?.protocolIconURL)
          }
          if let platform = launchpad.launchpad?.platform, !platform.isEmpty {
            infoRow(L.t("expanded_state.sections.about.created_via"), value: platform, highlighted: launchpad.launchpad?.name?.isEmpty == false,
                    icon: "􁝸", neutralTitle: true, valueIconURL: launchpad.launchpad?.platformIconURL)
          }
        }
      }
    }
  }

  private var marketSection: some View {
    VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.market_stats.title"), icon: "􀑃", isOpen: $marketOpen)
      if marketOpen {
        if !marketStats.isEmpty { marketCard }
        if metadataLoading && metadata == nil {
          VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
              HStack {
                BlockSkeleton(borderRadius: 18).frame(width: 120, height: 20)
                Spacer()
                BlockSkeleton(borderRadius: 18).frame(width: 50, height: 20)
              }
              .padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
              .background(index.isMultiple(of: 2) ? accent.opacity(0.03) : .clear, in: RoundedRectangle(cornerRadius: 14))
            }
          }
          .accessibilityHidden(true)
        } else if let metadata {
          let creator = metadata.rainbowTokenDetails?.onchainData?.creatorAddress
          let candidates: [(String, String?)] = [
            ("market_cap", metadata.marketCap.flatMap { $0.value == 0 ? nil : formattedStat(quote?.marketData?.circulatingMarketCap.flatMap(Double.init) ?? $0.value, currency: true) }),
            ("volume_24_hours", metadata.volume1d.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: true) }),
            ("created", asset.creationDate.map { formattedCreationDate($0) }),
            ("fully_diluted_valuation", metadata.fullyDilutedValuation.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: true) }),
            ("circulating_supply", metadata.circulatingSupply.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: false) }),
            ("max_supply", metadata.totalSupply.flatMap { $0.value == 0 ? nil : formattedStat($0.value, currency: false) })
          ]
          let items = candidates.compactMap { key, value in value.map { (key, $0) } }
          let visibleCount = creator == nil ? 3 : 2
          if items.isEmpty {
            RText(L.t("expanded_state.asset.no_data_available"), .body17, weight: .heavy, token: .labelQuaternary, align: .center).opacity(0.8)
              .frame(maxWidth: .infinity).padding(.vertical, 24)
          } else {
            VStack(spacing: 4) {
              if let creator {
                creatorRow(creator, label: L.t("expanded_state.sections.market_stats.created_by"), icon: "􀫸", highlighted: true)
              }
              ForEach(Array((statsExpanded ? items : Array(items.prefix(visibleCount))).enumerated()), id: \.offset) { index, item in
                infoRow(L.t("expanded_state.sections.market_stats.\(item.0)"), value: item.1,
                        highlighted: (index + (creator == nil ? 0 : 1)).isMultiple(of: 2),
                        icon: marketIcon(item.0), neutralTitle: true)
              }
              if items.count > visibleCount {
                Button {
                  statsExpanded.toggle()
                } label: {
                  infoRow(L.t(statsExpanded ? "button.less" : "button.more"), value: "",
                          highlighted: ((statsExpanded ? items.count : visibleCount) + (creator == nil ? 0 : 1)).isMultiple(of: 2),
                          icon: statsExpanded ? "􀆇" : "􀆈")
                }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
          }
        } else {
          RText(L.t("expanded_state.asset.no_data_available"), .body17, weight: .heavy, token: .labelQuaternary, align: .center)
            .opacity(0.8).frame(maxWidth: .infinity).padding(.vertical, 24)
        }
      }
    }
  }
  private func formattedCreationDate(_ date: Date) -> String {
    let seconds = abs(date.timeIntervalSinceNow)
    let days = Int(ceil(seconds / 86_400))
    let weeks = days / 7
    let months = Int(Double(days) / 30.44)
    let count: Int
    let key: String
    if days <= 1 {
      let hours = Int(seconds / 3_600)
      if hours == 0 {
        count = Int(seconds / 60)
        key = "minutes_ago"
      } else {
        count = hours
        key = hours == 1 ? "hour_ago" : "hours_ago"
      }
    } else if days < 7 {
      count = days
      key = "days_ago"
    } else if weeks == 1 {
      count = weeks
      key = "week_ago"
    } else if Double(days) < 30.44 {
      count = weeks
      key = "weeks_ago"
    } else if months == 1 {
      count = months
      key = "month_ago"
    } else if Double(days) < 365.25 {
      count = months
      key = "months_ago"
    } else {
      let formatter = DateFormatter()
      formatter.setLocalizedDateFormatFromTemplate("MMM yyyy")
      return formatter.string(from: date)
    }
    return "\(count) \(L.t("walletconnect.simulation.formatted_dates.\(key)"))"
  }


  private func formattedStat(_ value: Double, currency: Bool) -> String {
    if !currency {
      let magnitude = abs(value)
      let divisor: Double = magnitude >= 1_000_000_000 ? 1_000_000_000 : magnitude >= 1_000_000 ? 1_000_000 : magnitude >= 1_000 ? 1_000 : 1
      let suffix = divisor == 1_000_000_000 ? "b" : divisor == 1_000_000 ? "m" : divisor == 1_000 ? "k" : ""
      return (value / divisor).formatted(.number.precision(.fractionLength(0...1))) + suffix
    }
    let divisor: Double = value > 1_000_000_000 ? 1_000_000_000 : value > 1_000_000 ? 1_000_000 : 1
    let suffix = divisor == 1_000_000_000 ? "b" : divisor == 1_000_000 ? "m" : ""
    let amount = Decimal(value / divisor)
    let currency = NativeCurrency.selected
    let precision: Int
    if abs(amount) < 1 {
      let fraction = AmountFormatting.plainString(abs(amount)).split(separator: ".", omittingEmptySubsequences: false)
      let digits = fraction.count > 1 ? String(fraction[1]) : ""
      let first = digits.firstIndex { $0 != "0" }.map { digits.distance(from: digits.startIndex, to: $0) } ?? -1
      precision = max(0, min(first + 3, 8))
    } else {
      precision = min(currency.decimals, 3)
    }
    let rounded = AmountFormatting.round(amount, places: precision)
    let digits = AmountFormatting.decimalPlaces(rounded)
    let places = digits <= 2 ? (divisor == 1 ? 0 : 2) : digits
    let number = AmountFormatting.grouped(AmountFormatting.round(rounded, places: places), fractionDigits: places)
    return (currency.code == "RUB" ? "\(number) \(currency.symbol)" : currency.symbol + number) + suffix
  }


  private var marketCard: some View {
    VStack(spacing: 2) {
      HStack(spacing: 3) {
        ForEach(marketStats.indices, id: \.self) { index in
          let entry = marketStats[index]
          let shape = UnevenRoundedRectangle(topLeadingRadius: index == 0 ? 15 : 10,
                                             bottomLeadingRadius: 10, bottomTrailingRadius: 10,
                                             topTrailingRadius: index == marketStats.count - 1 ? 15 : 10)
          if index > 0 { Rectangle().fill(accent.opacity(0.06)).frame(width: 1, height: 20) }
          Button {
            selectedMarketTimeframe = entry.duration
          } label: {
            VStack(spacing: 9) {
              RText(entry.duration, .sub15, weight: .heavy, resolvedColor: { [self] mode, contextAccent in selectedMarketTimeframe == entry.duration ? RForeground.label.resolve(mode: mode, accent: contextAccent) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
              RText(String(format: "%.2f%%", entry.stats?.priceChangePct?.value ?? 0), .mini11, weight: .heavy,
                    resolvedColor: { [self] mode, contextAccent in (entry.stats?.priceChangePct?.value ?? 0) > 0 ? RForeground.green.resolve(mode: mode, accent: contextAccent) : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
            }
            .frame(maxWidth: .infinity).frame(height: 42)
            .background(selectedMarketTimeframe == entry.duration ? accent.opacity(0.12) : .clear, in: shape)
            .overlay(shape.stroke(selectedMarketTimeframe == entry.duration ? accent.opacity(0.06) : .clear, lineWidth: 1.33))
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
          }.fixedSize(horizontal: true, vertical: false)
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
    .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.06), lineWidth: 1))
  }

  private func marketNumber(_ number: FlexibleNumber?, currency: Bool) -> String {
    guard let value = number?.value else { return "–" }
    if currency {
      let magnitude = abs(value)
      let divisor: Double = magnitude >= 1_000_000_000 ? 1_000_000_000 : magnitude >= 1_000_000 ? 1_000_000 : magnitude >= 1_000 ? 1_000 : 1
      let suffix = divisor == 1_000_000_000 ? "b" : divisor == 1_000_000 ? "m" : divisor == 1_000 ? "k" : ""
      return "$" + (value / divisor).formatted(.number.precision(.fractionLength(0...1))) + suffix
    }
    return value.formatted(.number.precision(.fractionLength(0...2)))
  }

  private func marketValue(_ key: String, _ number: FlexibleNumber?, currency: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 8) {
        RText(L.t("market_data.\(key)"), .mini11, weight: .bold, token: .labelSecondary)
        RText(marketNumber(number, currency: currency), .sub15, weight: .heavy, token: .labelSecondary)
      }
      Rectangle().fill(accent.opacity(0.06)).frame(height: 1)
    }
  }

  private func marketPair(_ left: String, _ leftValue: FlexibleNumber?, _ right: String, _ rightValue: FlexibleNumber?, currency: Bool = false) -> some View {
    let leftNumber = max(leftValue?.value ?? 0, 0)
    let rightNumber = max(rightValue?.value ?? 0, 0)
    let ratio = leftNumber + rightNumber > 0 ? min(max(leftNumber / (leftNumber + rightNumber), 0.01), 0.99) : 0.5
    return VStack(spacing: 10) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 8) {
          RText(L.t("market_data.\(left)"), .mini11, weight: .bold, token: .labelSecondary)
          RText(marketNumber(leftValue, currency: currency), .sub15, weight: .heavy)
        }
        Spacer(minLength: 4)
        VStack(alignment: .trailing, spacing: 8) {
          RText(L.t("market_data.\(right)"), .mini11, weight: .bold, token: .labelSecondary)
          RText(marketNumber(rightValue, currency: currency), .sub15, weight: .heavy)
        }
      }
      GeometryReader { geometry in
        HStack(spacing: 3) {
          Capsule().fill(RColor.positive).frame(width: max(0, geometry.size.width - 3) * ratio)
          Capsule().fill(RColor.negative)
        }
      }.frame(height: 3)
    }
  }
  private var holderTabs: [(String, [SpotHolder])] {
    [("holding", holderLists.holding), ("unrealized", holderLists.unrealized), ("realized", holderLists.realized)]
      .filter { !$0.1.isEmpty }
  }

  private var holdersSection: some View {
    let tabs = holderTabs
    let current = tabs.first(where: { $0.0 == holderTab }) ?? tabs.first
    return VStack(alignment: .leading, spacing: 24) {
      sectionHeader("\(L.t("expanded_state.sections.top_holders.title_top")) \(L.t("expanded_state.sections.top_holders.title_holders"))", icon: "􀉫", isOpen: $holdersOpen)
      if holdersOpen {
        if holdersLoading && tabs.isEmpty {
          VStack(spacing: 8) {
            BlockSkeleton(borderRadius: 22).frame(height: 36)
            VStack(spacing: 1) {
              ForEach(0..<10, id: \.self) { _ in
                BlockSkeleton(borderRadius: 18).frame(height: 46).padding(.vertical, 6)
              }
            }
          }
          .accessibilityHidden(true)
        } else if let current {
          VStack(spacing: 8) {
          if tabs.count > 1 {
            HStack(spacing: 3) {
              ForEach(tabs, id: \.0) { tab in
                Button { holderTab = tab.0 } label: {
                  RText(L.t("expanded_state.sections.top_holders.\(tab.0)"), .body17, weight: .heavy,
                        resolvedColor: { [self] mode, contextAccent in current.0 == tab.0 ? accent : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1, align: .center)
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
                  HolderIdentity(holder: holder, holding: current.0 == "holding")
                  Spacer(minLength: 4)
                  VStack(alignment: .trailing, spacing: 10) {
                    let value = holder.value * usdToNativeRate
                    let display = current.0 == "holding"
                      ? pnlAmountDisplay(abs(value))
                      : (pnlAmountDisplay(abs(value)) == pnlAmountDisplay(0) ? "" : value < 0 ? "-" : "+") + pnlAmountDisplay(abs(value))
                    RText(display, .body17, weight: .semibold)
                    if current.0 != "holding", let percentage = holder.percentage {
                      RText(pnlPercentageDisplay(percentage), .sub15, weight: .bold, color: holder.value >= 0 ? RColor.positive : RColor.negative)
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
  }


  private var historySection: some View {
    let filtered = filteredInteractions
    return VStack(alignment: .leading, spacing: 24) {
      sectionHeader(L.t("expanded_state.sections.history.title"), icon: "􀐫", isOpen: $historyOpen)
      if historyOpen {
        if interactions.contains(where: { $0.label == "bought" }) && interactions.contains(where: { $0.label == "sold" }) {
          HStack(spacing: 4) {
            ForEach(["all", "buys", "sells"], id: \.self) { tab in
              Button {
                historyTab = tab
                historyExpanded = false
              } label: {
                RText(L.t("expanded_state.sections.history.tabs.\(tab)"), .caption13, weight: .bold,
                      resolvedColor: { [self] mode, contextAccent in historyTab == tab ? accent : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
                  .frame(maxWidth: .infinity).frame(height: 36)
                  .background(historyTab == tab ? accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12))
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
        }
        VStack(spacing: 24) {
          ForEach(Array((historyExpanded ? filtered[...] : filtered.prefix(4)).enumerated()), id: \.offset) { _, item in
            Button {
              if let value = item.explorerURL, let url = URL(string: value) { openURL(url) }
            } label: {
              VStack(spacing: 11) {
                HStack {
                  HStack(spacing: 5) {
                    RText(item.icon, .mini11, weight: .bold, resolvedColor: { [self] mode, contextAccent in item.direction == "IN" ? accent : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
                    RText(L.t("expanded_state.sections.history.\(item.label)"), .caption13, weight: .semibold, resolvedColor: { [self] mode, contextAccent in item.direction == "IN" ? accent : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
                  }
                  Spacer()
                  if let timestamp = item.interactedAt?.value {
                    RText(Date(timeIntervalSince1970: timestamp).formatted(.dateTime.month(.abbreviated).day()), .caption13, token: .labelQuaternary)
                  }
                }
                HStack {
                  let amount = AmountFormatting.decimalAmount(raw: item.amount ?? "0", decimals: asset.decimals) ?? 0
                  HStack(spacing: 5) {
                    RText(item.direction == "IN" ? "+" : "−", .mini11, weight: .bold, token: .labelSecondary)
                    HStack(spacing: 0) {
                      RText(AmountFormatting.balanceDisplay(amount, decimals: asset.decimals, symbol: ""), .body17, token: .labelSecondary)
                      RText(asset.symbol, .body17, token: .labelQuaternary)
                    }
                  }
                  Spacer()
                  RText(AmountFormatting.nativeDisplay(amount * Decimal(item.price?.value ?? 0), currency: currency), .body17, token: .labelSecondary)
                }
              }.frame(height: 32, alignment: .top)
            }.buttonStyle(.pressAnimation(scaleTo: 0.94))
          }
          if filtered.count > 4 {
            Button {
              historyExpanded.toggle()
            } label: {
              RText(L.t(historyExpanded ? "expanded_state.sections.history.less" : "expanded_state.sections.history.more"),
                    .body17, weight: .heavy, color: accent, align: .center)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(accent.opacity(0.03), in: RoundedRectangle(cornerRadius: 20))
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            .padding(.top, -4)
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
      sectionHeader(L.t("expanded_state.sections.details.title"), icon: "􁜾", isOpen: $detailsOpen)
      if detailsOpen {
        VStack(alignment: .leading, spacing: 40) {
          VStack(spacing: 4) {
            ForEach(Array(detailLinks.enumerated()), id: \.offset) { index, item in
              Button {
                openURL(item.url)
              } label: {
                infoRow(L.t("expanded_state.asset.social.\(item.key)"), value: item.value,
                        highlighted: index.isMultiple(of: 2), icon: detailIcon(item.key), external: true)
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
          if let description = metadata?.description, !description.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
              RText(L.t("expanded_state.sections.about.what_is", ["assetName": asset.name]), .title20, weight: .bold, token: .labelSecondary)
              VStack(alignment: .leading, spacing: 16) {
                RText(descriptionExpanded ? description : truncatedDescription(description), RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .medium), token: .labelTertiary)
                if !descriptionExpanded && truncatedDescription(description) != description {
                  Button { descriptionExpanded = true } label: {
                    infoRow(L.t("button.more"), value: "", highlighted: true, icon: "􀆈")
                  }.buttonStyle(.pressAnimation(scaleTo: 0.96))
                }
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
      let value = ["twitter", "farcaster"].contains(key) ? "@\(url.lastPathComponent)" : (url.host ?? raw).replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression)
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

  private func marketIcon(_ key: String) -> String {
    switch key {
    case "market_cap": "􁎢"
    case "volume_24_hours": "􀣉"
    case "created": "􁖩"
    case "fully_diluted_valuation": "􀑀"
    case "circulating_supply": "􂣽"
    case "max_supply": "􀅃"
    default: ""
    }
  }

  private func detailIcon(_ key: String) -> String {
    switch key {
    case "website": "􀎞"
    case "twitter": "𝕏"
    case "search_on_twitter": "􀊫"
    case "farcaster": "farcaster"
    case "telegram": "telegram"
    default: "􀆪"
    }
  }

  private func infoRow(_ title: String, value: String, highlighted: Bool, icon: String? = nil,
                       neutralTitle: Bool = false, external: Bool = false, valueIconURL: String? = nil) -> some View {
    HStack(spacing: 12) {
      if let icon {
        if icon == "􀆇" || icon == "􀆈" {
          RText(icon, RainbowType(size: 10, lineHeight: 12, tracking: 0, weight: .black), color: accent, align: .center)
            .frame(width: 20, height: 20)
            .background(accent.opacity(0.06), in: Circle())
            .overlay(Circle().stroke(accent.opacity(0.04), lineWidth: 1.33))
        } else if icon == "farcaster" || icon == "telegram" {
          Image(icon == "farcaster" ? "ExpandedAssetFarcaster" : "ENSRecordTelegram")
            .renderingMode(.template).resizable().scaledToFit()
            .frame(width: icon == "farcaster" ? 17 : 23, height: 15)
            .foregroundStyle(accent)
            .frame(width: 20, height: 20)
        } else if icon == "𝕏" {
          Canvas { context, _ in
            var path = Path()
            path.addLines([
              CGPoint(x: 3.144, y: 3.295), CGPoint(x: 7.504, y: 3.295),
              CGPoint(x: 10.774, y: 7.955), CGPoint(x: 14.87, y: 3.295),
              CGPoint(x: 16.549, y: 3.295), CGPoint(x: 11.521, y: 9.018),
              CGPoint(x: 16.913, y: 16.706), CGPoint(x: 12.553, y: 16.706),
              CGPoint(x: 9.095, y: 11.776), CGPoint(x: 4.766, y: 16.706),
              CGPoint(x: 3.087, y: 16.706), CGPoint(x: 8.350, y: 10.715),
              CGPoint(x: 3.144, y: 3.295)
            ])
            path.closeSubpath()
            path.addLines([
              CGPoint(x: 5.478, y: 4.541), CGPoint(x: 13.301, y: 15.500),
              CGPoint(x: 14.571, y: 15.500), CGPoint(x: 6.748, y: 4.541),
              CGPoint(x: 5.478, y: 4.541)
            ])
            path.closeSubpath()
            context.fill(path, with: .color(accent), style: FillStyle(eoFill: true))
          }
          .frame(width: 20, height: 20)
        } else {
          RText(icon, RainbowType(size: 15, lineHeight: 20, tracking: 0, weight: .medium),
                resolvedColor: { [self] mode, contextAccent in neutralTitle ? RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) : accent }, align: .center)
            .frame(width: 20)
        }
      }
      RText(title, .body17, weight: neutralTitle ? .medium : .semibold, resolvedColor: { [self] mode, contextAccent in neutralTitle ? RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) : accent }, numberOfLines: 1)
      Spacer(minLength: 0)
      if let valueIconURL, let url = URL(string: valueIconURL) {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: 16, height: 16).clipShape(Circle())
          .padding(.trailing, -8)
      }
      RText(value, .body17, weight: .semibold,
            resolvedColor: { [self] mode, contextAccent in external ? accent.opacity(0.56) : neutralTitle ? accent : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) },
            numberOfLines: 1, align: .trailing)
      if external {
        RText("􀄯", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), color: accent, align: .center)
          .frame(width: 16)
      }
    }
    .padding(.leading, 10).padding(.trailing, 12).frame(height: 36)
    .background(highlighted ? accent.opacity(colorScheme == .dark ? 0.03 : 0.025) : .clear, in: RoundedRectangle(cornerRadius: 14))
  }

  private func creatorRow(_ address: String, label: String, icon: String, highlighted: Bool) -> some View {
    AssetCreatorRow(address: address, label: label, icon: icon, highlighted: highlighted, accent: accent)
  }

  private func sectionHeader(_ title: String, icon: String, isOpen: Binding<Bool>) -> some View {
    Button { isOpen.wrappedValue.toggle() } label: {
      HStack(spacing: 10) {
        RText(icon, RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .bold), color: accent, align: .center)
          .frame(width: 24)
        RText(title, .title20, weight: .heavy)
        Spacer()
        RText("􀆈", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .heavy), color: accent, align: .center)
          .frame(width: 24, height: 14)
          .rotationEffect(.degrees(isOpen.wrappedValue ? 0 : -90))
      }.contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.96))
  }

  private func stat(_ title: String, value: Double, currency: Bool, highlighted: Bool) -> some View {
    infoRow(title, value: (currency ? NativeCurrency.selected.symbol : "") + AmountFormatting.significantDigits(Decimal(value)), highlighted: highlighted)
  }
}

// ExpandedAssetSheetContext.tsx:147-162 supplies blueGreyDark as the primary color
// when an asset has no colors; useColorForAsset.ts:42-67 prefers that over the address palette.
private func expandedAssetColor(_ asset: WalletAsset, isDark: Bool) async -> Color {
  if asset.primaryColor == nil && asset.iconURL == nil && asset.address.lowercased() != "eth" {
    return RColor.Legacy.blueGreyDark
  }
  return await AssetColor.color(for: asset, isDark: isDark)
}


extension View {
  func expandedAssetSheet<Content: View>(
    item: Binding<WalletAsset?>,
    onDismiss: (() -> Void)? = nil,
    @ViewBuilder content: @escaping (WalletAsset) -> Content
  ) -> some View {
    modifier(ExpandedAssetSheetModifier(item: item, onDismiss: onDismiss, sheetContent: content))
  }
}

private struct ExpandedAssetSheetModifier<Sheet: View>: ViewModifier {
  @Binding var item: WalletAsset?
  let onDismiss: (() -> Void)?
  let sheetContent: (WalletAsset) -> Sheet
  @Environment(\.colorScheme) private var colorScheme
  @State private var accent: Color = RColor.Legacy.blueGreyDark

  func body(content: Content) -> some View {
    content
      .panModalSheet(item: $item, onDismiss: onDismiss, longFormHeight: .full, topOffset: 0,
                     cornerRadius: screenCornerRadius, backdropOpacity: 1,
                     background: colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white,
                     showsHandle: false, transitionDuration: 0.3, springDamping: 1,
                     content: sheetContent)
      .task(id: "\(item?.id ?? "")|\(colorScheme)") {
        if let item {
          let color = await expandedAssetColor(item, isDark: colorScheme == .dark)
          if !Task.isCancelled { accent = color }
        }
      }
  }
}
private struct AssetSwapSelection: Identifiable {
  let id = UUID()
  let prefill: SwapPrefill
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
  struct Platform: Decodable {
    let name: String?
    let platform: String?
    let protocolIconURL: String?
    let platformIconURL: String?
  }
  let creatorAddress: String?
  let launchpad: Platform?
}

private struct AssetInteraction: Codable {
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

private struct FlexibleNumber: Codable {
  let value: Double
  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let number = try? container.decode(Double.self) { value = number }
    else if let number = Double(try container.decode(String.self)) { value = number }
    else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid number") }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(value)
  }
}


private enum AssetSheetAPI {

  private struct Envelope<T: Decodable>: Decodable { let data: Payload<T>?; struct Payload<U: Decodable>: Decodable { let token: U? } }


  static func metadata(asset: WalletAsset) async throws -> AssetSheetMetadata? {
    let query = "query tokenMetadata($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { description creationDate transferable type marketCap volume1d fullyDilutedValuation circulatingSupply totalSupply rainbow rainbowTokenDetails { onchainData { creatorAddress } } links { homepage { url } rainbow { url } twitter { url } farcaster { url } telegram { url } other { url } } launchpad { creatorAddress launchpad { name platform protocolIconURL platformIconURL } } } }"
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
    let labels = ["5m": "5m", "5min": "5m", "1h": "1h", "1hr": "1h",
                  "4h": "4h", "4hr": "4h", "24h": "24h", "24hr": "24h"]
    return response.data?.stats?.summary?.compactMap { entry in
      guard let entry, let label = labels[entry.duration] else { return nil }
      return AssetMarketSummary(duration: label, stats: entry.stats)
    } ?? []
  }

  static func cachedInteractions(asset: WalletAsset, account: String) -> [AssetInteraction]? {
    WalletDataCache.load([AssetInteraction].self, name: "token-interactions-\(asset.chainId)", address: asset.address, currency: NativeCurrency.selected.code + "-" + account, version: 2, maxAge: 4 * 7 * 24 * 60 * 60)
  }

  static func interactions(asset: WalletAsset, account: String) async throws -> [AssetInteraction] {
    let currency = NativeCurrency.selected.code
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
      "variables": ["chainID": asset.chainId, "address": account, "tokenAddress": asset.address, "currency": currency]
    ])
    let response: Response = try await decodeSuccessfulResponse(request)
    let result = response.data?.tokenInteractions?.compactMap { $0 } ?? []
    WalletDataCache.save(result, name: "token-interactions-\(asset.chainId)", address: asset.address, currency: currency + "-" + account, version: 2)
    return result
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
enum CandleResolution: String, CaseIterable {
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
  let count: Int
  let bars: [ChartCandle]

  private enum CodingKeys: String, CodingKey { case result, metadata }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let p = try container.decode(Result.self, forKey: .result).payload
    count = try container.decode(Metadata.self, forKey: .metadata).count
    let length = [p.c.count, p.h.count, p.l.count, p.o.count, p.t.count, p.v.count].min() ?? 0
    let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let standard = ISO8601DateFormatter()
    bars = (0..<length).compactMap { index in
      guard let date = fractional.date(from: p.t[index]) ?? standard.date(from: p.t[index]),
            let open = Double(p.o[index]), let high = Double(p.h[index]), let low = Double(p.l[index]),
            let close = Double(p.c[index]), let volume = Double(p.v[index]),
            [open, high, low, close, volume].allSatisfy(\.isFinite) else { return nil }
      return ChartCandle(date: date, open: open, high: high, low: low, close: close, volume: volume)
    }.sorted { $0.date < $1.date }
  }
}

@MainActor enum AssetCandleCache {
  struct Value {
    let candles: [ChartCandle]
    let hasHistory: Bool
  }

  // RN candlestickStore.ts:49-50 retains entries for two minutes and marks them stale after five seconds.
  static let query = QueryCache<String, Value>(staleTime: 5, cacheTime: 120)

  static func key(asset: WalletAsset, resolution: String, currency: String) -> String {
    "\(asset.id)|\(resolution)|\(currency)"
  }

  static func prefetch(_ asset: WalletAsset?) {
    guard let asset, Preference<Bool>.showCandles.value,
          ExperimentalFlags.isOn(.candlestickCharts) || RemoteConfigStore.shared.bool("candlestick_charts_enabled") else { return }
    // RN candlestickStore.ts:130-142 skips prefetch when the stored chart type is line.
    let resolution = CandleResolution(rawValue: Preference<String>.candleResolution.value) ?? .hour
    let currency = NativeCurrency.selected.code
    let key = key(asset: asset, resolution: resolution.rawValue, currency: currency)
    query.prefetch(key) {
      let response = try await request(asset: asset, resolution: resolution.rawValue, currency: currency, count: 200)
      return Value(candles: response.bars, hasHistory: response.count >= 200)
    }
  }

  fileprivate static func request(asset: WalletAsset, resolution: String, currency: String, count: Int, start: TimeInterval? = nil) async throws -> CandleResponse {
    var query = [URLQueryItem(name: "currency", value: currency.lowercased()),
                 URLQueryItem(name: "requested_candles", value: String(count)),
                 URLQueryItem(name: "resolution", value: resolution),
                 URLQueryItem(name: "token_id", value: "\(asset.address):\(asset.chainId)")]
    if let start { query.append(URLQueryItem(name: "start_time", value: String(Int(start)))) }
    return try await PlatformClient().get("/tokens/charts/GetCandleChart", query: query)
  }
}

private struct AssetCandlestickChart: View {
  let asset: WalletAsset
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.scenePhase) private var scenePhase
  let accent: Color
  private var selectorBackground: Color { colorScheme == .dark ? accent.interpolated(to: .black, t: 0.8) : .white }
  @Binding var displayedPrice: Double?
  @Binding var displayedChange: Double?
  @Binding var isInspecting: Bool
  @Binding var timeframeLabel: String
  @Binding var inspectedPrice: Double?
  @AppStorage(.candleResolution) private var resolutionValue: String
  private var resolution: CandleResolution {
    get { CandleResolution(rawValue: resolutionValue) ?? .hour }
    nonmutating set { resolutionValue = newValue.rawValue }
  }
  @State private var candles: [ChartCandle] = []
  @State private var loading = true
  @State private var historyFailed = false
  @State private var refreshFailed = false
  @State private var hasHistory = true
  @State private var loadingHistory = false
  @State private var historyTask: Task<Void, Never>?
  @Binding var snapSignal: Int

  var body: some View {
    VStack(spacing: 0) {
      CandlestickChart(candles: candles, symbol: asset.symbol, accent: accent,
                       background: selectorBackground,
                       // CandlestickChart.tsx:2054-2055 uses the same empty state after a failed load.
                       loading: loading,
                       onLoadHistory: {
                         guard scenePhase == .active, historyTask == nil, !loadingHistory else { return }
                         historyTask = Task {
                           await loadHistory()
                           if !Task.isCancelled { historyTask = nil }
                         }
                       },
                       displayedPrice: $displayedPrice, displayedChange: $displayedChange,
                       isInspecting: $isInspecting, snapSignal: snapSignal)
        .id(resolution)
    }
    .onChange(of: displayedPrice, initial: true) { _, value in inspectedPrice = isInspecting ? value : nil }
    .onChange(of: isInspecting) { _, value in inspectedPrice = value ? displayedPrice : nil }
    .onDisappear { inspectedPrice = nil; historyTask?.cancel(); historyTask = nil }
    .onChange(of: resolution, initial: true) { _, value in timeframeLabel = value.label }
    .task(id: "\(asset.id):\(resolution.rawValue):\(NativeCurrency.selected.code):\(scenePhase)") {
      historyTask?.cancel()
      historyTask = nil
      guard scenePhase == .active else { return }
      let requested = resolution
      let currency = NativeCurrency.selected.code
      let key = AssetCandleCache.key(asset: asset, resolution: requested.rawValue, currency: currency)
      let cached = AssetCandleCache.query.cached(key)?.value
      candles = cached?.candles ?? []
      hasHistory = cached?.hasHistory ?? true
      loading = cached == nil
      historyFailed = false; refreshFailed = false
      do {
        let response = try await AssetCandleCache.query.fetch(key) {
          let response = try await AssetCandleCache.request(asset: asset, resolution: requested.rawValue, currency: currency, count: 200)
          return AssetCandleCache.Value(candles: response.bars, hasHistory: response.count >= 200)
        }
        guard !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code else { return }
        if cached == nil {
          candles = response.candles
          hasHistory = response.hasHistory
        } else if response.candles != candles {
          merge(response.candles)
        }
        if let entry = AssetCandleCache.query.cached(key) {
          AssetCandleCache.query.set(.init(candles: candles, hasHistory: hasHistory), for: key, fetchedAt: entry.fetchedAt)
        }
        loading = false
      } catch {
        guard !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code else { return }
        loading = false
      }
      while !Task.isCancelled {
        // RN candlestickStore.ts:50 uses a five-second default stale time.
        do { try await Task.sleep(for: .seconds(5)) } catch { break }
        do {
          let response = try await AssetCandleCache.query.fetch(key, force: true) {
            let response = try await AssetCandleCache.request(asset: asset, resolution: requested.rawValue, currency: currency, count: 200)
            return AssetCandleCache.Value(candles: response.bars, hasHistory: response.count >= 200)
          }
          guard !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code else { return }
          merge(response.candles)
          AssetCandleCache.query.set(.init(candles: candles, hasHistory: hasHistory), for: key)
          refreshFailed = false
          if !candles.isEmpty { loading = false }
        } catch {
          guard !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code else { return }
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
    let currency = NativeCurrency.selected.code
    let key = AssetCandleCache.key(asset: asset, resolution: requested.rawValue, currency: currency)
    let count = min(500, 5000 - candles.count)
    do {
      let response = try await AssetCandleCache.request(asset: asset, resolution: requested.rawValue, currency: currency, count: count, start: first.date.timeIntervalSince1970)
      guard !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code else { return }
      let previous = candles.first?.date
      merge(response.bars)
      historyFailed = false
      hasHistory = response.count >= count && candles.count < 5000 && candles.first?.date != previous
      if let entry = AssetCandleCache.query.cached(key) {
        AssetCandleCache.query.set(.init(candles: candles, hasHistory: hasHistory), for: key, fetchedAt: entry.fetchedAt)
      } else {
        AssetCandleCache.query.set(.init(candles: candles, hasHistory: hasHistory), for: key)
      }
    } catch {
      if !Task.isCancelled, requested == resolution, currency == NativeCurrency.selected.code { historyFailed = true }
    }
  }

  private func merge(_ incoming: [ChartCandle]) {
    var byDate = Dictionary(candles.map { ($0.date, $0) }, uniquingKeysWith: { _, new in new })
    for candle in incoming { byDate[candle.date] = candle }
    candles = Array(byDate.values.sorted { $0.date < $1.date }.suffix(5000))
  }

}

private struct HolderIdentity: View {
  let holder: SpotHolder
  let holding: Bool
  @State private var name: String?
  @State private var avatar: URL?

  private var displayName: String { AssetIdentity.displayName(name, address: holder.address) }

  var body: some View {
    HStack(spacing: 12) {
      Group {
        if let avatar {
          AccountAvatarImage(url: avatar) { RColor.Legacy.skeleton }.clipShape(Circle())
        } else {
          Text(AccountProfile.addressHashedEmoji(holder.address)).frame(width: 32, height: 32)
            .background(RColor.avatarPalette[AccountProfile.addressHashedColorIndex(holder.address)], in: Circle())
        }
      }.frame(width: 32, height: 32)
      VStack(alignment: .leading, spacing: 10) {
        RText(displayName, .body17, weight: .semibold, numberOfLines: 1)
        if holding, let percentage = holder.percentage {
          RText("\(percentage < Decimal(string: "0.01")! ? "<0.01%" : String(format: "%.2f%%", NSDecimalNumber(decimal: percentage).doubleValue)) \(L.t("expanded_state.sections.top_holders.of_supply"))", .caption13, weight: .semibold, token: .labelQuaternary)
        } else if let subtitle = holder.subtitle {
          RText("\(L.t("spot_pnl_sheet.avg_entry")) \(subtitle)", .caption13, weight: .semibold, token: .labelQuaternary)
        }
      }
    }
    .task(id: holder.address) {
      name = nil
      avatar = nil
      let identity = await AssetIdentity.resolve(address: holder.address)
      guard !Task.isCancelled else { return }
      name = identity.name
      avatar = identity.avatar
    }
  }
}
