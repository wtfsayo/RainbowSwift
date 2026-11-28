// Port of src/screens/WalletScreen/WalletScreen.tsx
// Port of WalletScreen → RecyclerAssetList2 (src/components/asset-list/RecyclerAssetList2/index.tsx),
// laid out from the cell sequence in src/helpers/buildWalletSections.tsx (withBriefBalanceSection)
// and heights in core/ViewDimensions.tsx.
// ProfileAvatarRow.tsx:30-57,167-180; useAccountAccentColor.ts:14-25: image avatar and its dominant accent.
// usePersistentDominantColorFromImage.ts:13-32; imgix.ts:61-80,125-134: sign at 40pt or fall back to the original URL.
// ProfileNameRow.tsx:113, CaretDownIcon.tsx:8-14: 22×9 stroked caret.
// useShowSportsTab.ts:4-5: activity button only with Polymarket outside test mode.
// buildWalletSections.tsx:424-431,500-509; helpers/assets.ts:270-283: loading and collectibles sections.
// useWalletSummaryStore.ts:15-27 and useWalletSectionsData.ts:101-109,138-139:
// summary availability controls row presence; useLiveWalletBalance.ts:16-53 supplies the displayed value.
// buildWalletSections.tsx:424-431,500-509: NFT-only wallets show only the ETH card.
// EthCard.tsx:142,257-273: the buy button follows f2c_enabled.
// ProfileActionButtonsRow.tsx:160,178 and useAddCashRoute.ts: watching actions route through the router.
//
// Profile rows are wrapped in ProfileRowWrapper (marginTop -ProfileStickyHeaderHeight 52), which cancels
// the leading 52pt PROFILE_STICKY_HEADER cell. Content origin is the safe-area top, so the visual
// positions (from safe-area top) are:
//   PROFILE_AVATAR_ROW_SPACE_BEFORE 24 → PROFILE_AVATAR_ROW 80 → SPACE_AFTER 15
//   → PROFILE_NAME_ROW 16 → SPACE_AFTER 19
//   → [PROFILE_BALANCE_ROW 24 → SPACE_AFTER 24]           only when hasTokens || loading
//   → PROFILE_ACTION_BUTTONS_ROW 80
//   → hasTokens ? ACTION_BUTTONS_ROW_SPACE_AFTER 24 : BIG_EMPTY_WALLET_SPACER 32
//   → content: COIN cells (59) | LOADING_ASSETS ×5 (59) | empty-wallet cards
//   → CLAIMABLES → POSITIONS, omitted while assets load and when the respective section has no data.
// Empty wallet: RECEIVE_CARD 174, EMPTY_WALLET_SPACER 20, ETH_CARD 284.3, EMPTY_WALLET_SPACER 20,
//   LEARN_CARD 185, BIG_EMPTY_WALLET_SPACER 32, DISCOVER_MORE_BUTTON 40 (discover enabled).
// ExternalScrollView adds paddingBottom 100 + safe-area bottom.
// CoinDivider: visible pinned coins first, then standard/small; edit mode selects rows,
// exposes Pin/Unpin and Hide/Unhide, then appends dimmed hidden coins after visible rows.
// RNBW card: 131 high, radius 28, gradient 340x260 blur 40, outer 62 coin and clipped 61/122 coins.
//
// NavbarOverlay (same file): navbar 60 at safe-area top, inset 20, QR (U+1003B9) left, menu (U+100360) right.
//   background (surfacePrimary): opacity 0 → 1 once scrolled past yOffset (= insets.top)
//   shadow black, radius 20, y 4, opacity 0 → 0.2 over [yOffset, yOffset + 19]
//   ProfileNameRow "header" title: opacity 0 → 1 over [yOffset, yOffset + 38]
// ProfileAvatarRow scroll: opacity 1 → 0, translateY 0 → 12, scale 1 → 0.5 over [1, navbarHeight + insets.top].
import SwiftUI
import UIKit

struct WalletView: View {
  @Environment(AppRouter.self) private var router
  var onOpenActivity: () -> Void

  @Environment(AppModel.self) private var app
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.colorScheme) private var colorScheme
  @State private var scrollY: CGFloat = 0
  @State private var scrollState = WalletScrollState()
  @State private var toastVisible = false
  @State private var ethCard = EthCardLoader()
  @State private var ethBadgeURL: URL? = BackendNetworksStore.shared.networks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
  @State private var nftStore = NFTStore()
  @State private var summaryBalance: Decimal? = {
    guard let data = UserDefaults.standard.data(forKey: "wallets"),
          let wallets = try? JSONDecoder().decode([Account].self, from: data),
          let address = WalletDataCache.selectedAddress else { return nil }
    return WalletSummaryClient.cachedBalance(address: address, addresses: wallets.map(\.address), currency: NativeCurrency.selected.code)
  }()
  @State private var summaryKey = (WalletDataCache.selectedAddress ?? "").lowercased() + "|" + NativeCurrency.selected.code.lowercased()
  @State private var accountGeneration = 0
  @State private var liveTokens = LiveTokenStore()
  @State private var balancePositions = PositionsStore()
  @State private var balanceClaimables = ClaimablesStore()
  @State private var smallBalancesOpen = false
  private let coinPreferences = CoinListPreferences.shared
  @State private var selectedAsset: WalletAsset?
  @State private var sendAfterAssetDismissal = false
  @State private var assetSendPrefill: SendPrefill?
  @State private var showAvatarBuilder = false
  @State private var showAvatarPicker = false
  @State private var showProfile = false
  @State private var showRegistration = false
  @State private var showWalletError = false
  @State private var restoreAfterError = false
  @State private var showRestore = false
  @State private var backupAfterRestore = false
  @State private var showBackupPrompt = false
  @State private var avatarEmoji = ""
  @State private var avatarColor = 0
  @State private var ownsENS = false
  @State private var hasENSAvatar = false
  @State private var showScanner = false
  @State private var scannedProfile: String?
  @State private var scanEthereumURL: String?
  @State private var paymentError: String?
  @State private var learnURL: URL?
  @State private var showLearn = false
  @AppStorage("nativeCurrency") private var currencyCode = NativeCurrency.usd.code
  @AppStorage("experimental.ENS Profiles") private var profilesEnabled = true
  @AppStorage("experimental.RNBW Rewards") private var rewardsEnabled = false
  @AppStorage("experimental.RNBW Membership") private var membershipEnabled = false
  @AppStorage("experimental.Defi Positions") private var defiPositionsEnabled = true
  @AppStorage("experimental.Claimables") private var claimablesEnabled = false
  @AppStorage("dismissed-rnbw-feature-card") private var dismissedRnbwCard = false
  @State private var perps = PerpsStore.shared
  @State private var conversion = CurrencyConversionStore.shared
  private var usdToNativeRate: Decimal { conversion.rate(for: currencyCode) }
  @State private var polymarket = PolymarketBrowseStore()
  @State private var polymarketWallet = PolymarketStore()
  @State private var closePerpsPosition: PerpsClearinghouse.PositionEntry.Position?
  @State private var selectedPolymarketPosition: PolymarketPosition?

  private let navbarHeight: CGFloat = 60

  var body: some View {
    GeometryReader { geo in
      let safeTop = geo.safeAreaInsets.top
      ZStack(alignment: .top) {
        ScrollView {
          VStack(spacing: 0) {
            profileHeader(safeTop: safeTop)
            content
          }
          .padding(.bottom, 100 + geo.safeAreaInsets.bottom)
          .background(WalletScrollConfiguration(state: scrollState, onRefresh: refreshWallet))
        }
        .scrollIndicators(.visible)
        .scrollTargetBehavior(WalletFlickMomentum(state: scrollState))
        .modifier(ScrollOffsetReader(offset: $scrollY))
        .scrollDismissesKeyboard(.never)
        // RawRecyclerList.tsx:113 useOnTabReselect → scrollToOffset(0, -topInset, animated).
        .onChange(of: router.reselections[.wallet]) { _, _ in
          guard let scrollView = scrollState.scrollView else { return }
          scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: true)
        }

        NavbarOverlay(
          accent: accent,
          name: profileName,
          scrollY: scrollY,
          yOffset: safeTop,
          safeTop: safeTop,
          onPressQR: { showScanner = true },
          onSelectQRCode: { router.present(.receive) },
          onPressActivity: onOpenActivity,
          onPressSettings: { router.presentSettings() },
          onPressConnectedApps: { router.present(.connectedApps) },
          onPressProfile: { router.present(.changeWallet) },
          onLongPressProfile: copyAddress
        )

        Toast(text: "\u{100063} Address Copied", isVisible: toastVisible)
        if showAvatarBuilder {
          AvatarBuilder(emoji: $avatarEmoji, colorIndex: $avatarColor, onChange: { emoji, color in
            app.account?.emoji = emoji
            app.account?.colorIndex = color
            app.account?.avatarURL = nil
          }, onClose: { showAvatarBuilder = false })
        }
      }
      .background(RColor.surfacePrimary.ignoresSafeArea())
    }
    // WalletScreen.tsx:87 testID="wallet-screen"
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("wallet-screen")
    .sheet(isPresented: $showLearn) {
      if let learnURL { LearnWebViewScreen(url: learnURL) }
    }
    .sheet(item: $selectedPolymarketPosition) { position in
      PolymarketEventScreen(eventId: position.eventId)
    }
    .panModalSheet(isPresented: Binding(get: { closePerpsPosition != nil }, set: { if !$0 { closePerpsPosition = nil } }), longFormHeight: .content, cornerRadius: 0, background: .clear, showsHandle: false) {
      if let closePerpsPosition {
        PerpsClosePositionSheet(position: closePerpsPosition).environment(perps).panModalContent()
      }
    }
    .expandedAssetSheet(item: $selectedAsset, onDismiss: {
      if sendAfterAssetDismissal {
        sendAfterAssetDismissal = false
        router.presentSend(assetSendPrefill)
        assetSendPrefill = nil
      }
    }) { asset in
      ExpandedAssetSheet(asset: asset) {
        assetSendPrefill = SendPrefill(recipient: nil, assetAddress: asset.address, chainId: asset.chainId, amount: nil)
        sendAfterAssetDismissal = true
        selectedAsset = nil
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("expanded-asset-sheet")
    }
    .sheet(isPresented: $showProfile, onDismiss: { scannedProfile = nil }) {
      if let name = scannedProfile ?? app.account?.ens { ProfileSheet(addressOrName: name, isPreview: false) }
    }
    .sheet(isPresented: $showRegistration) {
      RegisterENSFlow(initialName: ownsENS ? app.account?.ens : nil)
    }
    .sheet(isPresented: $showWalletError, onDismiss: {
      if restoreAfterError {
        restoreAfterError = false
        showRestore = true
      }
    }) {
      WalletErrorSheet(onRestore: { restoreAfterError = true })
    }
    .sheet(isPresented: $showRestore, onDismiss: {
      if backupAfterRestore {
        backupAfterRestore = false
        showBackupPrompt = true
      }
    }) {
      ImportOrWatchWalletSheet(type: .import) { completion in
        backupAfterRestore = completion == .backupCloud
        showRestore = false
      }
    }
    .sheet(isPresented: $showBackupPrompt, onDismiss: {
      BackupsStore.recordPromptDismissal()
      router.sheetDidDismiss()
    }) {
      BackupPrompt(variant: .cloud) { showBackupPrompt = false }
    }
    .sheet(isPresented: $showAvatarPicker) {
      ENSImagePicker { picked in
        if let picked { app.account?.avatarURL = picked.url }
        showAvatarPicker = false
      }
    }
    .task(id: "\(app.account?.address ?? "")|\(app.account?.ens ?? "")|\(profilesEnabled)") {
      await loadAvatarProfile()
    }
    .task(id: "\(app.account?.id.uuidString ?? "")|\(app.account?.avatarURL?.absoluteString ?? "")") {
      await app.loadAccountAccent()
    }
    .onAppear {
      if router.scannerRequested { router.scannerRequested = false; showScanner = true }
    }
    .onChange(of: router.scannerRequested) { _, requested in
      if requested { router.scannerRequested = false; showScanner = true }
    }
    .fullScreenCover(isPresented: $showScanner, onDismiss: {
      if scannedProfile != nil { showProfile = true }
      else if let url = scanEthereumURL {
        scanEthereumURL = nil
        openPaymentRequest(url)
      }
    }) {
      QRScannerScreen { value in
        if value.hasPrefix("ethereum:") { scanEthereumURL = value }
        else { scannedProfile = value }
        showScanner = false
      }
    }
    .alert("Unable to open payment request", isPresented: Binding(
      get: { paymentError != nil }, set: { if !$0 { paymentError = nil } }
    )) {
      Button(L.t("button.ok")) { paymentError = nil }
    } message: {
      Text(paymentError ?? "")
    }
    // useWalletSummaryStore.ts:47-58: retry 10 (storesjs backoff), refetched every 2 min (staleTime) while mounted.
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)") {
      guard let address = app.account?.address else { summaryBalance = nil; return }
      summaryBalance = WalletSummaryClient.cachedBalance(address: address, addresses: app.wallets.map(\.address), currency: currencyCode)
      summaryKey = address.lowercased() + "|" + currencyCode.lowercased()
      while !Task.isCancelled {
        let balance = try? await QueryRetry.run(retries: 10) {
          try await WalletSummaryClient().balance(address: address, addresses: app.wallets.map(\.address), currency: currencyCode)
        }
        guard !Task.isCancelled, app.account?.address == address else { return }
        if let balance {
          summaryBalance = balance
          WalletSummaryClient.saveBalance(balance, address: address, addresses: app.wallets.map(\.address), currency: currencyCode)
        }
        do { try await Task.sleep(for: .seconds(120)) } catch { return }
      }
    }
    .onChange(of: app.account?.address, initial: true) { _, address in
      nftStore.restore(address: address ?? "")
    }
    .onChange(of: app.nftRefreshRequest) { _, _ in
      guard let address = app.account?.address else { return }
      Task {
        await nftStore.load(address: address, staleTime: 0)
        await nftStore.loadCollection(id: "mainnet_0x57f1887a8bf19b14fc0df6fd9b2acc9af147ea85", force: true)
      }
    }
    .onChange(of: "\(app.account?.address ?? "")|\(currencyCode)", initial: true) { _, _ in
      accountGeneration += 1
      let address = app.account?.address ?? ""
      coinPreferences.load(address: address)
      balancePositions.restore(address: address, currency: currencyCode)
      perps.restore(address: address)
      polymarketWallet.restoreWallet(owner: address)
      polymarket.restorePositions(address: polymarketWallet.walletAddress)
      balanceClaimables.restore(address: address, currency: currencyCode)
    }
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)") {
      guard let address = app.account?.address else { return }
      let currency = currencyCode
      let generation = accountGeneration
      guard let chains = try? await WalletSummaryClient().supportedChains(),
            !Task.isCancelled, accountGeneration == generation,
            app.account?.address == address, currencyCode == currency else { return }
      async let positions: Void = {
        guard !Task.isCancelled, accountGeneration == generation, app.account?.address == address, currencyCode == currency else { return }
        await balancePositions.load(address: address, currency: currency, chainIds: chains.positions)
      }()
      async let claimables: Void = {
        guard !Task.isCancelled, accountGeneration == generation, app.account?.address == address, currencyCode == currency else { return }
        await balanceClaimables.load(address: address, currency: currency, chainIds: chains.all)
      }()
      _ = await (positions, claimables)
    }
    .task(id: app.account?.address ?? "") {
      guard let address = app.account?.address else { return }
      while !Task.isCancelled, app.account?.address == address {
        let fetch = Task { await nftStore.load(address: address) }
        await fetch.value
        do { try await Task.sleep(for: .seconds(600)) } catch { return }
      }
    }
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)|\(ownedAssets.map(\.id).joined(separator: ","))") {
      while !Task.isCancelled {
        do { try await liveTokens.refresh(assets: ownedAssets, currency: currencyCode) }
        catch { }
        do { try await Task.sleep(for: LiveTokenStore.refreshInterval) }
        catch { return }
      }
    }
    .task(id: currencyCode) {
      let currency = currencyCode
      while !Task.isCancelled {
        await conversion.refresh(currency: currency)
        do { try await Task.sleep(for: .seconds(60)) } catch { return }
      }
    }
    .task(id: currencyCode) {
      async let networks = try? BackendNetworksClient().fetchNetworks()
      await ethCard.load()
      let loadedNetworks = await networks
      if let loadedNetworks {
        ethBadgeURL = loadedNetworks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
      }
    }
    .task(id: "\(app.account?.address ?? "")|\(currencyCode)|\(remoteConfig.bool("perps_enabled"))|\(remoteConfig.bool("polymarket_enabled"))") {
      coinPreferences.load(address: app.account?.address ?? "")
      smallBalancesOpen = false
      await app.refreshUserAssets()
      if !AppEnvironment.isTest, remoteConfig.bool("perps_enabled"), let address = app.account?.address {
        await perps.refreshMarkets()
        await perps.refresh(address: address)
      }
      if !AppEnvironment.isTest && remoteConfig.bool("polymarket_enabled"), let address = app.account?.address {
        await polymarketWallet.loadWallet(owner: address)
        await polymarket.loadPositions(address: polymarketWallet.walletAddress)
      }
    }
  }

  private func refreshWallet() async {
    async let minimum: Void = { do { try await Task.sleep(for: .milliseconds(1250)) } catch {} }()
    async let assets: Void = app.refreshUserAssets()
    async let eth: Void = ethCard.load()
    async let walletInfo: Void = app.refreshWalletInfo()
    async let networks = try? BackendNetworksClient().fetchNetworks()
    if let address = app.account?.address {
      let currency = currencyCode
      let generation = accountGeneration
      let addresses = app.wallets.map(\.address)
      Task { await nftStore.refreshTokenPreferences(address: address) }
      Task {
        if let balance = try? await WalletSummaryClient().balance(address: address, addresses: addresses, currency: currency),
           accountGeneration == generation, app.account?.address == address, currencyCode == currency {
          summaryBalance = balance
          WalletSummaryClient.saveBalance(balance, address: address, addresses: addresses, currency: currency)
        }
      }
      async let nfts: Void = nftStore.load(address: address, staleTime: 5)
      async let perpRefresh: Void = perps.refresh(address: address)
      async let marketRefresh: Void = {
        await polymarketWallet.loadWallet(owner: address)
        await polymarket.loadPositions(address: polymarketWallet.walletAddress)
      }()
      async let sectionRefresh: Void = {
        guard let chains = try? await WalletSummaryClient().supportedChains(),
              accountGeneration == generation, app.account?.address == address, currencyCode == currency else { return }
        async let positions: Void = {
          guard accountGeneration == generation, app.account?.address == address, currencyCode == currency else { return }
          await balancePositions.load(address: address, currency: currency, chainIds: chains.positions)
        }()
        async let claimables: Void = {
          guard accountGeneration == generation, app.account?.address == address, currencyCode == currency else { return }
          await balanceClaimables.load(address: address, currency: currency, chainIds: chains.all)
        }()
        _ = await (positions, claimables)
      }()
      _ = await (nfts, perpRefresh, marketRefresh, sectionRefresh)
    }
    let loadedNetworks = await networks
    if let loadedNetworks {
      ethBadgeURL = loadedNetworks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
    }
    _ = await (minimum, assets, eth, walletInfo)
    await app.refreshWalletInfo(useCachedENS: true)
    await loadAvatarProfile()
  }

  // MARK: - Profile header
  private var profileName: String {
    guard let account = app.account else { return "" }
    let abbreviatedENS: String? = account.ens.map { name in
      let parts = name.components(separatedBy: ".")
      guard parts.count > 1, !name.hasPrefix("0x"), let first = parts.first, first.utf16.count > 22 else { return name }
      let label = first as NSString
      return label.substring(to: 16) + "..." + label.substring(from: label.length - 4) + "." + parts.dropFirst().joined(separator: ".")
    }
    var label = account.label ?? ""
    if let first = label.first, first.unicodeScalars.contains(where: { scalar in
      let value = scalar.value
      return value > 0xFFFF || (0x2700...0x27BF).contains(value) ||
        (0x2600...0x26FF).contains(value) || (0x2190...0x21FF).contains(value) ||
        [0x3299, 0x3297, 0x303D, 0x3030, 0x24C2, 0x203C, 0x2049, 0x25B6, 0x25C0,
         0x00A9, 0x00AE, 0x2122, 0x2139, 0x2B05, 0x2B06, 0x2B07, 0x2B1B, 0x2B1C,
         0x2B50, 0x2B55, 0x231A, 0x231B, 0x2328, 0x23CF, 0x2934, 0x2935, 0x20E3].contains(value) ||
        (0x25AA...0x25AB).contains(value) || (0x25FB...0x25FE).contains(value) ||
        (0x23E9...0x23F3).contains(value) || (0x23F8...0x23FA).contains(value)
    }) {
      label = String(label.dropFirst(2))
    }
    let customLabel = !label.isEmpty && label != account.ens && label != account.address ? label : nil
    label = customLabel ?? account.ens ?? ""
    if !label.isEmpty && label != account.address { return label }
    if let ens = abbreviatedENS, !ens.isEmpty { return ens }
    return AccountProfile.abbreviateAddress(account.address, truncationLength: 4, firstSectionLength: 4)
  }


  @ViewBuilder
  private func profileHeader(safeTop: CGFloat) -> some View {
    let collapse = min(max((scrollY - 1) / (navbarHeight + safeTop - 1), 0), 1)
    VStack(spacing: 0) {
      Color.clear.frame(height: 24)
      Group {
        if profilesEnabled && hasENSAvatar && app.account?.ens != nil {
          Button { showProfile = true } label: { avatar }
        } else {
          Menu { avatarMenuItems } label: { avatar }
        }
      }
      .buttonStyle(.pressAnimation())
      .opacity(1 - collapse)
      .scaleEffect(1 - 0.5 * collapse)
      .offset(y: 12 * collapse)
      .frame(height: 80)
      Color.clear.frame(height: 15)
      ProfileNameRow(name: profileName, onPress: { router.present(.changeWallet) }, onLongPress: copyAddress)
        .frame(height: 16)
      Color.clear.frame(height: 19)
      if showsBalanceRow {
        ProfileBalanceRow(balance: liveBalanceDisplay)
          .frame(height: 24)
        Color.clear.frame(height: 24)
      }
      ProfileActionButtonsRow(
        accent: accent,
        isCashEnabled: router.isCashEnabled,
        isDamagedWallet: isDamagedWallet,
        onBuy: { if isDamagedWallet { showWalletError = true } else { router.presentBuy() } },
        onSwap: { router.presentSwap(nil) },
        onSend: { router.presentSend(nil) },
        onCopy: { if isDamagedWallet { showWalletError = true } else { copyAddress() } }
      )
      .frame(height: 80)
      Color.clear.frame(height: hasTokens ? 24 : 32)
    }
  }

  private var avatar: some View {
    ProfileAvatarRow(accent: accent, emoji: app.account?.emoji ?? "", imageURL: app.account?.avatarURL)
  }

  @ViewBuilder
  private var avatarMenuItems: some View {
    if profilesEnabled && ownsENS {
      if canEditProfile {
        Button(L.t("profiles.profile_avatar.edit_profile"), systemImage: "pencil.circle") { showRegistration = true }
      }
      Button(L.t("profiles.profile_avatar.view_profile"), systemImage: "person.crop.circle") { showProfile = true }
    } else if canEditProfile {
      Button(L.t("profiles.profile_avatar.create_profile"), systemImage: "person.crop.circle") { showRegistration = true }
    }
    Button(L.t("profiles.profile_avatar.choose_from_library"), systemImage: "photo.on.rectangle.angled") { showAvatarPicker = true }
    if app.account?.avatarURL != nil {
      Button(L.t("profiles.profile_avatar.remove_photo")) { app.account?.avatarURL = nil }
    } else {
      Button(L.t("profiles.profile_avatar.pick_emoji"), systemImage: "face.smiling") {
        avatarEmoji = app.account?.emoji ?? ""
        avatarColor = app.account?.colorIndex ?? 0
        showAvatarBuilder = true
      }
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    if !AppEnvironment.isTest && (rewardsEnabled || remoteConfig.bool("rnbw_rewards_enabled")) && !dismissedRnbwCard {
      Color.clear.frame(height: 16)
      rnbwFeatureCard
      Color.clear.frame(height: 24)
    }
    if hasPerpsContent {
      perpsSection
      if hasPolymarketContent { polymarketSection }
      if hasTokens || isLoadingUserAssets {
        Color.clear.frame(height: 10)
        RText(L.t("account.tab_tokens"), .heading22, weight: .heavy)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 19).frame(height: 48)
      }
    }
    if hasTokens {
      ForEach(assetsAboveDivider) { asset in
        coinRow(asset)
          .recyclerCell(height: 59)
      }
      CoinDivider(
        balance: assetsBelowDivider.reduce(Decimal.zero) { $0 + $1.nativeValue },
        hasSmallBalances: !assetsBelowDivider.isEmpty,
        isOpen: $smallBalancesOpen,
        preferences: coinPreferences
      )
      if (smallBalancesOpen || coinPreferences.isEditing) && (!assetsBelowDivider.isEmpty || (coinPreferences.isEditing && !hiddenAssets.isEmpty)) {
        Color.clear.frame(height: 13)
        ForEach(assetsBelowDivider + (coinPreferences.isEditing ? hiddenAssets : [])) { asset in
          coinRow(asset)
            .recyclerCell(height: 59)
        }
      }
    } else if isLoadingUserAssets {
      ForEach(0..<5, id: \.self) { _ in AssetListItemSkeleton() }
    } else {
      if nftStore.collections.isEmpty {
        CardRowWrapper {
          ReceiveAssetsCard(accent: accent, isAccentLoaded: app.account.map { !$0.address.isEmpty && (!$0.emoji.isEmpty || $0.avatarURL != nil) } ?? false, onPressQRCode: { router.present(.receive) }, onPressCopy: copyAddress)
        }
        .recyclerCell(height: 174)
        Color.clear.frame(height: 20)
      }
      CardRowWrapper {
        EthCard(
          price: ethCard.price,
          priceChange24h: ethCard.priceChange24h,
          chartPoints: ethCard.chartPoints,
          accent: accent,
          chainBadgeURL: ethBadgeURL,
          addCashEnabled: remoteConfig.bool("f2c_enabled"),
          isCashEnabled: router.isCashEnabled,
          onPressAsset: {
            if let price = ethCard.price {
              selectedAsset = WalletAsset(externalETHPrice: price, change: ethCard.priceChange24h)
            }
          },
          onPressBuy: { if isDamagedWallet { showWalletError = true } else { router.presentBuy() } }
        )
      }
      .recyclerCell(height: 284.3)
      if nftStore.collections.isEmpty {
        Color.clear.frame(height: 20)
        CardRowWrapper {
          RotatingLearnCard { url in learnURL = url; showLearn = true }
        }
        .recyclerCell(height: 185)
        Color.clear.frame(height: 32)
        if remoteConfig.bool("discover_enabled") {
          CardRowWrapper {
            DiscoverMoreButton(accent: accent, discoverEnabled: true,
                               onPress: { router.selectedTab = .discover })
          }
          .recyclerCell(height: 40)
        }
      }
    }
    if !hasPerpsContent && !AppEnvironment.isTest && remoteConfig.bool("perps_enabled") {
      perpsSection
    }
    if !AppEnvironment.isTest && remoteConfig.bool("polymarket_enabled") && (!hasPerpsContent || !hasPolymarketContent) {
      polymarketSection
    }
    if !coinPreferences.isEditing, let address = app.account?.address {
      if !isLoadingUserAssets && !AppEnvironment.isTest {
        if remoteConfig.bool("claimables") || claimablesEnabled {
          ClaimablesSection(address: address, store: balanceClaimables)
        }
        if defiPositionsEnabled {
          PositionsSection(address: address, store: balancePositions)
        }
      }
      if ExperimentalFlags.isOn(.nftsEnabled) || remoteConfig.bool("nfts_enabled") {
        CollectiblesSection(address: address, store: nftStore)
      }
    }
  }

  private var perpsPositions: [(dex: String, position: PerpsClearinghouse.PositionEntry.Position)] {
    perps.accounts.keys.sorted().flatMap { dex in
      (perps.accounts[dex]?.assetPositions ?? []).map { (dex: dex, position: $0.position) }
        .filter { (Decimal(string: $0.position.szi) ?? 0) != 0 }
    }.sorted { perpsPositionEquity($0.position) > perpsPositionEquity($1.position) }
  }

  private var hasPerpsContent: Bool {
    !AppEnvironment.isTest && remoteConfig.bool("perps_enabled") &&
      ((perps.availableBalance ?? 0) != 0 || !perpsPositions.isEmpty)
  }

  private var hasPolymarketContent: Bool {
    !AppEnvironment.isTest && remoteConfig.bool("polymarket_enabled") && ((polymarketWallet.collateralBalance ?? 0) > 0 || !polymarket.positions.isEmpty)
  }

  private var polymarketSection: some View {
    VStack(spacing: 0) {
      if !hasPolymarketContent { Color.clear.frame(height: 8) }
      Button { router.present(.polymarket) } label: {
        HStack(spacing: 8) {
          RText(L.t("account.tab_polymarket"), .heading22, weight: .heavy)
          RText("􀆊", RainbowType(size: 14, lineHeight: 18, tracking: 0, weight: .heavy), color: accent, align: .center)
            .frame(width: 28, height: 28)
            .background(accent.opacity(0.16), in: Circle())
          Spacer()
          if let balance = polymarketWallet.collateralBalance, hasPolymarketContent {
            RText(AmountFormatting.nativeDisplay(balance + Decimal(polymarket.positions.reduce(0) { $0 + $1.currentValue })), .title20, weight: .bold)
          }
        }.padding(.horizontal, 20).frame(height: 48).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 1.05))
      if hasPolymarketContent {
        WalletAvailableBalanceRow(balance: polymarketWallet.collateralBalance ?? 0) { router.present(.polymarket) }
      }
      ForEach(polymarket.positions) { position in
        WalletPolymarketPositionRow(position: position) { selectedPolymarketPosition = position }
      }
    }
  }

  private var perpsSection: some View {
    VStack(spacing: 0) {
      if !hasPerpsContent { Color.clear.frame(height: 8) }
      Button { router.present(.perps) } label: {
        HStack(spacing: 8) {
          RText(L.t("account.tab_perps"), .heading22, weight: .heavy)
          RText("􀆊", RainbowType(size: 14, lineHeight: 18, tracking: 0, weight: .heavy), color: accent, align: .center)
            .frame(width: 28, height: 28)
            .background(accent.opacity(0.16), in: Circle())
          Spacer()
          if let value = perps.accountValue { RText(AmountFormatting.nativeDisplay(value * usdToNativeRate), .title20, weight: .bold) }
        }.padding(.horizontal, 20).frame(height: 48).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 1.05))
      if hasPerpsContent {
        WalletAvailableBalanceRow(balance: perps.availableBalance ?? 0) { router.present(.perps) }
        ForEach(Array(perpsPositions.enumerated()), id: \.offset) { _, entry in
          let position = entry.position
          let symbol = position.coin.contains(":") || entry.dex.isEmpty ? position.coin : "\(entry.dex):\(position.coin)"
          WalletPerpsPositionRow(position: position, market: perps.markets.first { $0.symbol == symbol }) { market in
            router.perpsDestination = .market(market)
            router.present(.perps)
          } onClose: {
            closePerpsPosition = PerpsClearinghouse.PositionEntry.Position(
              coin: symbol, szi: position.szi, leverage: position.leverage, liquidationPx: position.liquidationPx,
              entryPx: position.entryPx, positionValue: position.positionValue, unrealizedPnl: position.unrealizedPnl,
              returnOnEquity: position.returnOnEquity, marginUsed: position.marginUsed, cumFunding: position.cumFunding
            )
          }
        }
      }
    }
  }

  private var rnbwFeatureCard: some View {
    CardRowWrapper {
      ZStack(alignment: .topTrailing) {
        Button {
          router.present(membershipEnabled || remoteConfig.bool("rnbw_membership_enabled") ? .membership : .rewards)
        } label: {
          HStack(spacing: 12) {
            Image("RnbwCoin").resizable().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 14) {
              RText(L.t("rnbw_rewards.introduction.introducing").uppercased(), .caption13, weight: .heavy, resolvedColor: { [self] mode, contextAccent in colorScheme == .dark ? RForeground.labelQuaternary.resolve(mode: mode, accent: contextAccent) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
              HStack(spacing: 6) {
                RText(L.t("rnbw_rewards.introduction.rainbow_token"), .heading22, weight: .heavy)
                Text("\u{100BFB}").font(.custom(RainbowWeight.heavy.rawValue, size: 13))
                  .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.3) : RColor.labelQuaternary)
              }
              RText(L.t("rnbw_rewards.feature_card.subtitle"), .sub15, weight: .semibold, resolvedColor: { [self] mode, contextAccent in colorScheme == .dark ? RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) : RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) })
            }.frame(maxWidth: 192, alignment: .leading)
            Spacer(minLength: 0)
          }.padding(.leading, 18).frame(maxWidth: .infinity, minHeight: 131)
            .background {
              GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                  RoundedRectangle(cornerRadius: 28)
                    .fill(colorScheme == .dark ? Color(hex: 0x677483).opacity(0.06) : Color(hex: 0xF5D66C).opacity(0.6))
                    .overlay {
                      if colorScheme == .dark {
                        RoundedRectangle(cornerRadius: 160)
                          .fill(LinearGradient(stops: [
                            .init(color: Color(hex: 0x3887F2), location: 0.12),
                            .init(color: Color(hex: 0x40F5CC), location: 0.4),
                            .init(color: Color(hex: 0xFF9129), location: 0.68),
                            .init(color: Color(hex: 0xFFE636), location: 0.92)
                          ], startPoint: .leading, endPoint: .trailing))
                          .frame(width: 340, height: 260).blur(radius: 40).opacity(0.12)
                          .offset(y: 88.5)
                          .frame(width: geometry.size.width, height: 131)
                          .clipShape(RoundedRectangle(cornerRadius: 28))
                      }
                    }
                    .overlay {
                      RoundedRectangle(cornerRadius: 28)
                        .stroke(colorScheme == .dark ? Color(hex: 0x9CA4AD).opacity(0.06) : Color(hex: 0xF5D66C).opacity(0.2),
                                lineWidth: colorScheme == .dark ? 1 : 4.0 / 3.0)
                    }
                  ZStack(alignment: .topLeading) {
                    featureCoin(size: 61, rotation: 23.8, opacity: 0.6, blur: 1)
                      .position(x: 90.5, y: 145.5)
                    featureCoin(size: 122, rotation: -13.4, opacity: 0.6, blur: 2)
                      .position(x: geometry.size.width - 26, y: 110)
                  }
                  .frame(width: geometry.size.width, height: 131)
                  .clipShape(RoundedRectangle(cornerRadius: 28))
                  featureCoin(size: 62, rotation: 11, opacity: 0.9, blur: 1.5)
                    .position(x: geometry.size.width - 71, y: 9)
                }
              }
              .allowsHitTesting(false).accessibilityHidden(true)
            }
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
        Button { dismissedRnbwCard = true } label: {
          RText("􀆄", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), color: .white, align: .center)
            .frame(width: 28, height: 28)
            .background(Color.black.opacity(0.32), in: Circle())
            .frame(width: 44, height: 44)
        }.buttonStyle(.pressAnimation(scaleTo: 0.8)).accessibilityLabel(L.t("button.dismiss"))
          .padding(8)
      }
    }.frame(height: 131)
  }

  private func featureCoin(size: CGFloat, rotation: Double, opacity: Double, blur: CGFloat) -> some View {
    Image("RnbwCoin").resizable().frame(width: size, height: size)
      .rotationEffect(.degrees(rotation)).opacity(opacity).blur(radius: blur)
  }

  // MARK: - State

  private var accent: Color { app.accentColor }

  private var ownedAssets: [WalletAsset] { app.userAssets ?? [] }

  private var hiddenAssets: [WalletAsset] {
    ownedAssets.filter { coinPreferences.hidden.contains($0.id) }
  }

  private var visibleAssets: [WalletAsset] {
    ownedAssets.filter { !coinPreferences.hidden.contains($0.id) }
  }

  private var groupedAssets: (above: [WalletAsset], below: [WalletAsset]) {
    let pinned = visibleAssets.filter { coinPreferences.pinned.contains($0.id) }
    let threshold: Decimal = switch currencyCode {
    case "ETH": Decimal(string: "0.003")!
    case "CNY": 5
    case "KRW": 1000
    case "RUB", "INR": 75
    case "JPY": 100
    case "TRY": 8
    case "NZD": Decimal(string: "1.5")!
    case "ZAR": 15
    default: 1
    }
    let standard = visibleAssets.filter { !coinPreferences.pinned.contains($0.id) && $0.nativeValue > threshold }
    let small = visibleAssets.filter { !coinPreferences.pinned.contains($0.id) && $0.nativeValue <= threshold }
    let regular = pinned + standard
    let count = max(pinned.count, 5)
    if regular.isEmpty { return (Array(small.prefix(5)), Array(small.dropFirst(5))) }
    return (Array(regular.prefix(count)), Array(regular.dropFirst(count)) + small)
  }

  private var assetsAboveDivider: [WalletAsset] { groupedAssets.above }
  private var assetsBelowDivider: [WalletAsset] { groupedAssets.below }

  private func coinRow(_ asset: WalletAsset) -> some View {
    BalanceCoinRow(asset: asset, liveQuote: liveTokens.quotes["\(asset.address):\(asset.chainId)".lowercased()], isEditing: coinPreferences.isEditing,
                   isHidden: coinPreferences.hidden.contains(asset.id),
                   isPinned: coinPreferences.pinned.contains(asset.id),
                   isSelected: coinPreferences.selected.contains(asset.id)) {
      if coinPreferences.isEditing { coinPreferences.toggleSelection(asset.id) }
      else { selectedAsset = asset }
    }
  }

  private var hasTokens: Bool { !ownedAssets.isEmpty }
  private var isLoadingUserAssets: Bool { app.userAssets == nil && app.userAssetsLoading }
  private var currentSummary: Decimal? {
    guard let address = app.account?.address else { return nil }
    let key = address.lowercased() + "|" + currencyCode.lowercased()
    return key == summaryKey ? summaryBalance : WalletSummaryClient.cachedBalance(address: address, addresses: app.wallets.map(\.address), currency: currencyCode)
  }
  private var showsBalanceRow: Bool { hasTokens || isLoadingUserAssets || currentSummary == nil }

  private var liveBalanceDisplay: String? {
    let initialAssets = ownedAssets.reduce(Decimal.zero) { $0 + $1.nativeValue }
    if app.userAssets == nil, let summary = currentSummary { return AmountFormatting.nativeDisplay(summary) }
    if initialAssets == 0 && isLoadingUserAssets { return nil }
    let assets = initialAssets == 0 ? Decimal.zero : ownedAssets.reduce(Decimal.zero) { total, asset in
      let quote = liveTokens.quotes["\(asset.address):\(asset.chainId)".lowercased()]
      return total + (quote?.walletValue(amount: asset.amount) ?? asset.nativeValue)
    }
    let totals = balancePositions.positions?.totals
    let positions = max(0, (Decimal(string: totals?.total.amount ?? "") ?? 0) -
                           (Decimal(string: totals?.locked.amount ?? "") ?? 0))
    let claimables = (balanceClaimables.claimables ?? []).reduce(Decimal.zero) { $0 + $1.totalValue }
    let perpsValue = (perps.accountValue ?? 0) * usdToNativeRate
    let polymarketValue = (polymarketWallet.collateralBalance ?? 0) +
      Decimal(polymarket.positions.reduce(0) { $0 + $1.currentValue })
    return AmountFormatting.nativeDisplay(assets + positions + claimables + perpsValue + polymarketValue)
  }

  private var canEditProfile: Bool {
    guard let account = app.account, !account.isReadOnly else { return false }
    // useOnAvatarPress passes bare ETH_ADDRESS ("eth") to getLegacyUserAsset,
    // whose keys are unique IDs such as "eth_1".
    return (ownedAssets.first { $0.id == "eth" }?.amount ?? 0) != 0
  }

  private var isDamagedWallet: Bool {
    guard let account = app.account else { return false }
    return WalletService.shared.isDamaged(account)
  }

  private func openPaymentRequest(_ uri: String) {
    guard let components = URLComponents(string: uri), components.scheme == "ethereum" else {
      paymentError = L.t("wallet.alerts.invalid_ethereum_url")
      return
    }
    let path = components.path.hasPrefix("pay-") ? String(components.path.dropFirst(4)) : components.path
    let parts = path.split(separator: "/", omittingEmptySubsequences: false)
    let targetParts = parts[0].split(separator: "@", omittingEmptySubsequences: false)
    guard parts.count <= 2, targetParts.count <= 2, !targetParts[0].isEmpty,
          let chainId = targetParts.count == 2 ? Int(targetParts[1]) : 1 else {
      paymentError = L.t("wallet.alerts.invalid_ethereum_url")
      return
    }
    let target = String(targetParts[0])
    let function = parts.count == 2 ? String(parts[1]) : nil
    guard function == nil || function == "transfer" else {
      paymentError = L.t("wallet.alerts.this_action_not_supported")
      return
    }
    let asset = ownedAssets.first {
      $0.chainId == chainId && (function == nil ? $0.isNativeAsset : $0.address.caseInsensitiveCompare(target) == .orderedSame)
    }
    guard let asset, asset.amount > 0 else {
      paymentError = L.t("wallet.alerts.dont_have_asset_in_wallet")
      return
    }
    let query = components.queryItems ?? []
    let recipient = function == nil ? target : query.first(where: { $0.name == "address" })?.value
    let rawAmount = query.first(where: { $0.name == (function == nil ? "value" : "uint256") })?.value
    var amount: Decimal?
    if let rawAmount {
      guard let raw = Decimal(string: rawAmount), raw >= 0, asset.decimals >= 0, asset.decimals <= 38 else {
        paymentError = L.t("wallet.alerts.invalid_ethereum_url")
        return
      }
      amount = raw / pow(Decimal(10), asset.decimals)
    }
    router.presentSend(SendPrefill(recipient: recipient, assetAddress: asset.address, chainId: chainId, amount: amount))
  }

  private func loadAvatarProfile() async {
    ownsENS = false
    hasENSAvatar = false
    guard profilesEnabled, let account = app.account, let name = account.ens,
          let node = EnsResolver.namehash(name) else { return }
    let resolver = EnsResolver()
    async let avatar = try? resolver.text(forName: name, key: "avatar")
    async let owner = try? EthereumRPC.mainnetReadOnly.ethCall(
      to: "0x00000000000C2E074eC69A0dFb2997BA6C7d2e1e",
      data: "0x02571be3" + node.dropFirst(2)
    )
    let (avatarRecord, ownerResult) = await (avatar, owner)
    guard !Task.isCancelled, profilesEnabled, app.account?.id == account.id, app.account?.ens == name else { return }
    hasENSAvatar = !(avatarRecord ?? "").isEmpty
    if let ownerResult, ownerResult.count == 66 {
      ownsENS = String(ownerResult.suffix(40)).lowercased() == String(account.address.dropFirst(2)).lowercased()
    }
  }

  private func copyAddress() {
    guard let address = app.account?.address else { return }
    UIPasteboard.general.string = address
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    guard !toastVisible else { return }
    toastVisible = true
    Task {
      try? await Task.sleep(for: .seconds(2))
      toastVisible = false
    }
  }
}

/// RecyclerListView cell: the slot height is fixed (ViewDimensions), the child keeps its own
/// height and overflows visibly, so a 174.1pt card in a 174pt slot is never compressed.
private extension View {
  func recyclerCell(height: CGFloat) -> some View {
    fixedSize(horizontal: false, vertical: true)
      .frame(height: height, alignment: .top)
  }
}

/// RN `contentOffset.y` (Animated.event on the ExternalScrollView). Content top inset is 0, so the
/// offset equals contentOffset.y + contentInsets.top. Also hides iOS 26's automatic scroll-edge
/// blur, which a bare UIScrollView (no navigation bar) in the RN app never shows.
private struct ScrollOffsetReader: ViewModifier {
  @Binding var offset: CGFloat

  func body(content: Content) -> some View {
    if #available(iOS 26, *) {
      content
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in offset = y }
        .scrollEdgeEffectHidden(true, for: .top)
    } else if #available(iOS 18, *) {
      content
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in offset = y }
    } else {
      content
    }
  }
}

/// ExternalScrollView's RCTScrollView settings: normal deceleration, no keyboard dismiss, no touch delay, bounces.
/// The safe-area top stays SwiftUI's automatic inset: RN's paddingTop(insets.top) equivalent that keeps
/// RefreshControl's resting position correct.
private final class WalletScrollState {
  weak var scrollView: UIScrollView?
}

private struct WalletScrollConfiguration: UIViewRepresentable {
  let state: WalletScrollState
  let onRefresh: () async -> Void

  func makeUIView(context: Context) -> ConfigurationView { ConfigurationView(state: state, onRefresh: onRefresh) }
  func updateUIView(_ view: ConfigurationView, context: Context) {
    view.onRefresh = onRefresh
    view.configureScrollView()
  }

  final class ConfigurationView: UIView {
    private let state: WalletScrollState
    private let refreshControl = UIRefreshControl()
    var onRefresh: () async -> Void

    init(state: WalletScrollState, onRefresh: @escaping () async -> Void) {
      self.state = state
      self.onRefresh = onRefresh
      super.init(frame: .zero)
      refreshControl.addTarget(self, action: #selector(refresh), for: .valueChanged)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMoveToSuperview() {
      super.didMoveToSuperview()
      configureScrollView()
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      configureScrollView()
    }

    @objc private func refresh() {
      Task { @MainActor in
        await onRefresh()
        refreshControl.endRefreshing()
      }
    }

    func configureScrollView() {
      var ancestor = superview
      while let view = ancestor {
        if let scrollView = view as? UIScrollView {
          scrollView.decelerationRate = .normal
          scrollView.keyboardDismissMode = .none
          scrollView.delaysContentTouches = false
          scrollView.bounces = true
          if scrollView.refreshControl !== refreshControl {
            scrollView.refreshControl = refreshControl
          }
          state.scrollView = scrollView
          return
        }
        ancestor = view.superview
      }
    }
  }
}

/// RN v2.0.50's wallet list (RecyclerListView over RCTScrollView) coasts much less after a flick than a plain UIScrollView.
/// Same simulator and Maestro swipes: finger tracking is identical (slow 3 s drag: 251 pt in both apps), but a
/// 260 pt / 300 ms flick coasts +63 pt in RN vs +259 pt at `.normal`. UIKit's rate can't express that (rates ≤ 0.993
/// coast like `.fast`, ≥ 0.994 like `.normal`), so the momentum travel is scaled at release instead — the same mechanism
/// as RN's RCTScrollViewComponentView endDraggingSensitivityMultiplier (RCTScrollViewComponentView.mm:641-650).
/// SwiftUI's proposed target for that flick coasts 189 pt, so the scale is 63/189.
private struct WalletFlickMomentum: ScrollTargetBehavior {
  static let momentumScale: CGFloat = 63.0 / 189.0
  let state: WalletScrollState

  func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
    guard context.velocity.dy != 0, let scrollView = state.scrollView else { return }
    let current = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
    target.rect.origin.y = current + (target.rect.origin.y - current) * Self.momentumScale
  }
}

// MARK: - ProfileAvatarRow / EmojiAvatar
// (profile-header/ProfileAvatarRow.tsx) 80pt circle, accent background, emoji fontSize 48 (iOS).
// Shadows: {0, 2, blur 8, 0.08, shadowFar} + {0, 8, blur 24, 0.3, shadowFar (dark)}.
// Press: ButtonPressAnimation (default 0.86) → profile/change wallet (single-wallet build: no-op).

struct ProfileAvatarRow: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  let accent: Color
  let emoji: String
  var imageURL: URL? = nil

  var body: some View {
    ZStack {
      if let imageURL {
        AccountAvatarImage(url: imageURL) { RColor.Legacy.skeleton }
        .clipShape(Circle())
      } else {
        Circle().fill(accent)
        Text(emoji.uppercased()).font(.system(size: 48))
      }
    }
    .rainbowColorMode(RAccentColor(accent).mode)
    .rainbowAccentColor(accent)
    .frame(width: 80, height: 80)
    .rainbowShadow([
      ShadowLayer(x: 0, y: 2, blur: 8, color: .black, opacity: 0.08),
      ShadowLayer(x: 0, y: 8, blur: 24, color: (colorMode?.isDark ?? (scheme == .dark)) ? .black : accent, opacity: 0.3),
    ])
    .accessibilityIdentifier("avatar-button")
  }
}

struct AccountAvatarImage<Placeholder: View>: View {
  let url: URL
  @ViewBuilder var placeholder: () -> Placeholder
  @State private var localImage: UIImage?

  var body: some View {
    Group {
      if url.isFileURL {
        if let localImage { Image(uiImage: localImage).resizable().scaledToFill() }
        else { placeholder() }
      } else {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { placeholder() }
      }
    }
    .task(id: url) {
      localImage = url.isFileURL ? UIImage(contentsOfFile: url.path) : nil
    }
  }
}

// MARK: - ProfileNameRow (profile-header/ProfileNameRow.tsx)
// Row gap 4: Text 22pt bold label, 1 line, ellipsize middle | caretDownIcon 22×9 secondary60.
// ButtonPressAnimation scaleTo 0.84; long press copies the address (haptic + toast).

struct ProfileNameRow: View {
  let name: String
  var onPress: () -> Void = {}
  var onLongPress: () -> Void = {}
  @State private var emojiTrigger = 0
  var body: some View {
    Button(action: onPress) {
      HStack(spacing: 4) {
        Text(name)
          .font(.custom(RainbowWeight.bold.rawValue, size: 22))
          .tracking(0.34)
          .foregroundColor(RColor.label)
          .lineLimit(1)
          .truncationMode(.middle)
          .modifier(CapsizeTrim(size: 22, lineHeight: 28))
        ProfileNameCaret()
          .stroke(RColor.secondary60, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
          .frame(width: 22, height: 9)
      }
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.84))
    .padding(16) // Bleed/Inset HIT_SLOP 16
    .contentShape(Rectangle())
    .onLongPressGesture {
      onLongPress()
      emojiTrigger += 1
    }
    .modifier(WalletFloatingEmojis(trigger: emojiTrigger, emoji: nil, distance: 150))
    .padding(-16)
    .accessibilityIdentifier("profile-name-\(name)")
  }
}

private struct ProfileNameCaret: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.width * 2 / 22, y: rect.height * 1.48 / 9))
    path.addLine(to: CGPoint(x: rect.width * 9.312 / 22, y: rect.height * 7.167 / 9))
    path.addQuadCurve(to: CGPoint(x: rect.width * 12.688 / 22, y: rect.height * 7.167 / 9),
                      control: CGPoint(x: rect.midX, y: rect.height * 8.48 / 9))
    path.addLine(to: CGPoint(x: rect.width * 20 / 22, y: rect.height * 1.48 / 9))
    return path
  }
}

// MARK: - ProfileBalanceRow (profile-header/ProfileBalanceRow.tsx)
// Box paddingHorizontal 36, height 24: AnimatedNumber 34pt heavy label (26pt when > 14 chars).
// Loading: Skeleton FakeText 200×24.

struct ProfileBalanceRow: View {
  let balance: String?

  var body: some View {
    if let balance {
      let type: RainbowType = balance.count > 14
        ? RainbowType(size: 26, lineHeight: 32, tracking: 0.36, weight: .heavy)
        : RainbowType(size: 34, lineHeight: 41, tracking: 0.38, weight: .heavy)
      AnimatedNumber(value: balance, type: type, weight: .heavy, easingMaskColor: RColor.surfacePrimary)
        .frame(maxWidth: .infinity)
        .frame(height: 24)
        .padding(.horizontal, 36)
    } else {
      Skeleton { FakeText(width: 200, height: 24) }
        .frame(width: 200, height: 24)
    }
  }
}

// MARK: - ProfileActionButtonsRow (profile-header/ProfileActionButtonsRow.tsx)
// Inset horizontal 17 → Columns (equal): Buy (add_cash) U+10004C | Swap U+100585 | Send U+10021F | Copy U+100405.
// ActionButton: ButtonPressAnimation (default 0.86, disabled when no onPress)
//   Stack space 10, centered:
//   ├── Box 60×60 radius 60, accent background; shadows {0, 8, blur 24, 0.3, shadowFar} + {0, 2, blur 6, 0.04}
//   │   └── Text "icon 23px" bold label
//   └── Text 14px/19px (Deprecated) medium secondary80

struct ProfileActionButtonsRow: View {
  @Environment(RemoteConfigStore.self) private var remoteConfig
  let accent: Color
  let isCashEnabled: Bool
  let isDamagedWallet: Bool
  let onBuy: (() -> Void)?
  let onSwap: (() -> Void)?
  let onSend: () -> Void
  let onCopy: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      // ProfileActionButtonsRow.tsx:147-183 — fixed testIDs; the buy label follows useAddCashRoute().isCashEnabled (:148).
      if remoteConfig.bool("f2c_enabled") {
        ActionButton(icon: "\u{10004C}", title: isCashEnabled ? L.t("cash.add_cash") : L.t("wallet.buy"), accent: accent, onPress: onBuy, identifier: "buy-button")
      }
      if remoteConfig.bool("swagg_enabled") {
        ActionButton(icon: "\u{100585}", title: L.t("button.swap"), accent: accent, onPress: onSwap, identifier: "swap-button")
      }
      ActionButton(icon: "\u{10021F}", title: L.t("button.send"), accent: accent, onPress: onSend, identifier: "send-button")
      ActionButton(icon: "\u{100405}", title: L.t("wallet.copy"), accent: accent, onPress: onCopy, identifier: "receive-button", emojiEnabled: !isDamagedWallet)
    }
    .rainbowAccentColor(accent)
    .padding(.horizontal, 17)
  }
}

private struct ActionButton: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  let icon: String
  let title: String
  let accent: Color
  let onPress: (() -> Void)?
  var identifier: String?
  var emojiEnabled = false
  @State private var emojiTrigger = 0

  private static let iconType = RainbowType(size: 23, lineHeight: 27, tracking: 0, weight: .bold)
  private static let labelType = RainbowType(size: 14, lineHeight: 19, tracking: 0.6, weight: .medium)

  var body: some View {
    Button {
      onPress?()
      if emojiEnabled { emojiTrigger += 1 }
    } label: {
      VStack(spacing: 10) {
        ZStack {
          Circle().fill(accent)
          RText(icon, Self.iconType, weight: .bold, token: .label, align: .center)
        }
        .rainbowColorMode(RAccentColor(accent).mode)
        .frame(width: 60, height: 60)
        .rainbowShadow([
          ShadowLayer(x: 0, y: 8, blur: 24, color: (colorMode?.isDark ?? (scheme == .dark)) ? .black : accent, opacity: 0.3),
          ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.04),
        ])
        RText(title, Self.labelType, weight: .medium, token: .secondary80, align: .center)
      }
      .frame(maxWidth: .infinity)
    }
    .modifier(WalletFloatingEmojis(trigger: emojiTrigger, emoji: "👍", distance: 250))
    .buttonStyle(.pressAnimation())
    .disabled(onPress == nil)
    .accessibilityLabel(title)
    .accessibilityIdentifier(identifier ?? "\(title.lowercased())-button")
  }
}

// FloatingEmojis.tsx and FloatingEmoji.tsx: one emoji per press, cleared 550 ms after the last press.
private struct WalletFloatingEmojis: ViewModifier {
  let trigger: Int
  let emoji: String?
  let distance: Double
  @State private var emojis: [WalletFloatingEmoji] = []

  func body(content: Content) -> some View {
    content
      .overlay(alignment: .topLeading) {
        ForEach(emojis) { item in
          WalletFloatingEmojiView(item: item, distance: distance)
        }
      }
      .onChange(of: trigger) { _, _ in
        let index = emojis.count
        let glyph = (index + 1).isMultiple(of: 7) ? "🌈" : emoji
        emojis.append(WalletFloatingEmoji(index: index, glyph: glyph, x: .random(in: 0...80), started: Date()))
      }
      .task(id: trigger) {
        guard trigger > 0 else { return }
        do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
        emojis.removeAll()
      }
  }
}

private struct WalletFloatingEmoji: Identifiable {
  let id = UUID()
  let index: Int
  let glyph: String?
  let x: CGFloat
  let started: Date
}

private struct WalletFloatingEmojiView: View {
  let item: WalletFloatingEmoji
  let distance: Double

  var body: some View {
    TimelineView(.animation) { timeline in
      let progress = min(max(timeline.date.timeIntervalSince(item.started) / 0.5, 0), 1)
      let traveled = progress * distance
      let scale = interpolate(traveled, points: [(0, 0), (15, 1.2), (30, 1.1), (50, 1), (distance, 0)])
      let rotation = interpolate(traveled, points: [(0, 0), (distance / 4, -2), (distance / 3, 0), (distance / 2, 2), (distance, 0)])
      let horizontal = progress * 50 * (item.index.isMultiple(of: 2) ? -1 : 1)
        * (item.index.isMultiple(of: 3) ? 3 : 2)
      if let glyph = item.glyph {
        Text(glyph)
          .font(.system(size: 50))
          .offset(x: horizontal, y: -traveled)
          .scaleEffect(scale)
          .rotationEffect(.degrees(rotation))
          .offset(x: item.x, y: -25)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }

  private func interpolate(_ value: Double, points: [(Double, Double)]) -> Double {
    for index in 1..<points.count where value <= points[index].0 {
      let (x0, y0) = points[index - 1]
      let (x1, y1) = points[index]
      return y0 + (y1 - y0) * (value - x0) / (x1 - x0)
    }
    return points.last!.1
  }
}

// MARK: - NavbarOverlay (RecyclerAssetList2/index.tsx) + Navbar + NavbarTextIcon

private struct NavbarOverlay: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(ActivityStore.self) private var activity
  @AppStorage("experimental.Polymarket") private var polymarketEnabled = false
  let accent: Color
  let name: String
  let scrollY: CGFloat
  let yOffset: CGFloat
  let safeTop: CGFloat
  let onPressQR: () -> Void
  let onSelectQRCode: () -> Void
  /// handleNavigateToActivity → Routes.PROFILE_SCREEN (shown while the sports tab replaces Activity)
  let onPressActivity: () -> Void
  let onPressSettings: () -> Void
  let onPressConnectedApps: () -> Void
  let onPressProfile: () -> Void
  let onLongPressProfile: () -> Void

  var body: some View {
    let past = scrollY >= yOffset
    let shadowProgress = min(max((scrollY - yOffset) / 19, 0), 1)
    let titleProgress = min(max((scrollY - yOffset) / 38, 0), 1)
    let isDark = colorMode?.isDark ?? (scheme == .dark)

    ZStack(alignment: .top) {
      RColor.surfacePrimary
        .frame(height: safeTop + 60)
        .shadow(color: (isDark ? Color.black.opacity(0.2) : RColor.Legacy.rowDividerExtraLight).opacity(shadowProgress),
                radius: isDark ? 20 : 0, x: 0, y: isDark ? 4 : 1)
        .opacity(past ? 1 : 0)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)

      ZStack {
        HStack {
          Button(action: onPressQR) { NavbarTextIcon(icon: "\u{1003B9}", color: accent) }
            .buttonStyle(.pressAnimation())
            .accessibilityLabel("QR Scanner")
          Spacer()
          // showSportsTab: Box flexDirection row, gap 12 → [settings DropdownMenu, ActivityIcon]
          HStack(spacing: 12) {
            // Navbar.tsx settings dropdown uses monochrome SF Symbols and enables Connected Apps.
            Menu {
              Button(L.t("settings.label"), systemImage: "gear", action: onPressSettings)
              Button(L.t("button.my_qr_code"), systemImage: "qrcode", action: onSelectQRCode)
              Button(L.t("wallet.connected_apps"), systemImage: "app.badge.checkmark", action: onPressConnectedApps)
            } label: {
              NavbarTextIcon(icon: "\u{100360}", color: accent)
            }
            .tint(RColor.label)
            .accessibilityIdentifier("settings-menu")

            if !AppEnvironment.isTest && (remoteConfig.bool("polymarket_enabled") || polymarketEnabled) {
              Button(action: onPressActivity) {
                if activity.pendingTransactions.isEmpty {
                  NavbarTextIcon(icon: "\u{10042B}", color: accent)
                } else {
                  WalletPendingActivityIcon(count: activity.pendingTransactions.count, accent: accent)
                }
              }
                .buttonStyle(.pressAnimation())
                .accessibilityLabel("Activity")
                .accessibilityIdentifier("activity-button")
            }
          }
        }
        .padding(.horizontal, 20)

        ProfileNameRow(name: name, onPress: onPressProfile, onLongPress: onLongPressProfile)
          .opacity(titleProgress)
          .allowsHitTesting(titleProgress >= 1)
          .offset(y: -2)
      }
      .frame(height: 60)
    }
  }
}

/// NavbarTextIcon: 36×36, radius 18, background accent @ 0.2 (dark); inner shadow black 0.3 radius 3 y 2;
/// Text "icon 17px" bold, accent color, centered.
private struct NavbarTextIcon: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var colorMode
  let icon: String
  let color: Color

  var body: some View {
    ZStack {
      Circle().fill(color.opacity((colorMode?.isDark ?? (scheme == .dark)) ? 0.2 : 0.1))
      RText(icon, RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .bold), weight: .bold, color: color, align: .center)
        .shadow(color: ((colorMode?.isDark ?? (scheme == .dark)) ? Color.black : color).opacity(0.3), radius: 3, x: 0, y: 2)
    }
    .frame(width: 36, height: 36)
  }
}

// Port of src/components/asset-list/RecyclerAssetList2/SectionAvailableBalance.tsx
private struct WalletAvailableBalanceRow: View {
  @Environment(\.colorScheme) private var scheme
  let balance: Decimal
  let onPress: () -> Void

  var body: some View {
    let color = RColor.Perps.usdcPrimary
    let background = LinearGradient(colors: [color.opacity(scheme == .dark ? 0.06 : 0.03), .clear], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: .trailing)
    let border = LinearGradient(colors: [color.opacity(scheme == .dark ? 0.06 : 0.02), .clear], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: .trailing)
    Button(action: onPress) {
      HStack(spacing: 4) {
        RText(L.t("perps.account.available_balance"), .body17Semibold, token: .labelTertiary)
        Spacer()
        AsyncImage(url: PolymarketDepositConfig.usdcIconURL) { image in
          image.resizable().scaledToFit()
        } placeholder: { Color.clear }
        .frame(width: 16, height: 16)
        RText(perpsFormatUSD(balance), .body17Semibold, token: .labelSecondary)
      }
      .padding(.leading, 12)
      .frame(height: 36)
      .background(background, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
    .padding(.leading, 16).padding(.trailing, 20)
    .frame(height: 48)
  }
}

private func perpsPositionEquity(_ position: PerpsClearinghouse.PositionEntry.Position) -> Decimal {
  (Decimal(string: position.marginUsed) ?? 0) +
    (position.leverage.type == "isolated" ? 0 : (Decimal(string: position.unrealizedPnl) ?? 0))
}

// Port of src/components/asset-list/RecyclerAssetList2/perps/PerpsPositionRow.tsx
private struct WalletPerpsPositionRow: View {
  let position: PerpsClearinghouse.PositionEntry.Position
  let market: PerpsMarket?
  let onOpen: (PerpsMarket) -> Void
  let onClose: () -> Void

  private var pnl: Decimal { Decimal(string: position.unrealizedPnl) ?? 0 }
  private var equity: Decimal { perpsPositionEquity(position) }
  private var isLong: Bool { (Decimal(string: position.szi) ?? 0) > 0 }

  var body: some View {
    VStack(spacing: 0) {
      Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
      Button {
        if let market { onOpen(market) }
      } label: {
        VStack(spacing: 16) {
          HStack(spacing: 8) {
            RainbowCoinIcon(icon: market?.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: position.coin, size: 20)
            RText(position.coin.components(separatedBy: ":").last ?? position.coin, .body17Semibold)
            RText("\(position.leverage.value)x", .mini11, weight: .heavy, token: .labelTertiary)
              .padding(.horizontal, 5.5).frame(height: 18).background(RColor.labelTertiary.opacity(0.08), in: Capsule())
            RText(L.t(isLong ? "perps.position_side.long" : "perps.position_side.short"), .mini11, weight: .heavy, color: isLong ? RColor.positive : RColor.negative)
              .padding(.horizontal, 6).frame(height: 18).background((isLong ? RColor.positive : RColor.negative).opacity(0.08), in: Capsule())
            Spacer(minLength: 0)
            RText(perpsFormatUSD(equity), .body17Semibold)
          }
          HStack(spacing: 4) {
            RText(L.t("perps.common.liq").uppercased(), .mini11, weight: .bold, token: .labelQuaternary)
            RText(position.liquidationPx.map(perpsAssetPrice) ?? L.t("perps.common.not_available"), .mini11, weight: .heavy, token: .labelTertiary)
            Spacer()
            RText("\(pnl < 0 ? "􀄩" : "􀄨") \(perpsFormatUSD(abs(pnl)))", .mini11, weight: .heavy, color: pnl < 0 ? RColor.negative : RColor.positive)
              .padding(.horizontal, 6).frame(height: 18)
              .background((pnl < 0 ? RColor.negative : RColor.positive).opacity(0.04), in: Capsule())
          }
        }.frame(maxWidth: .infinity).frame(height: 64).contentShape(Rectangle())
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.96))
      .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in
        if market != nil { onClose() }
      })
    }.padding(.horizontal, 20)
  }
}

// Port of src/components/asset-list/RecyclerAssetList2/polymarket/PolymarketPositionRow.tsx
private struct WalletPolymarketPositionRow: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.scenePhase) private var scenePhase
  @State private var livePrices = PolymarketLivePrices()
  @State private var eventColor: PolymarketThemeColor?
  let position: PolymarketPosition
  let onOpen: () -> Void

  private var accent: Color {
    let eventColor = eventColor ?? PolymarketTeamColors.colorBySeed(position.event?.id ?? position.eventId)
    let marketColor = position.market.map { PolymarketTeamColors.marketColors(market: $0, eventColor: eventColor).color } ?? eventColor
    return PolymarketTeamColors.positionColors(outcome: position.outcome, outcomeIndex: position.outcomeIndex ?? 0, teams: position.teams, marketColor: marketColor).color(isDark: scheme == .dark)
  }
  private var value: Decimal {
    let raw = livePrices.buy[position.tokenId] ?? position.currentPrice ?? 0
    let tick = position.market?.orderPriceMinTickSize ?? 0.01
    let rawPrice = Decimal(string: String(raw)) ?? 0
    let tickSize = Decimal(string: String(tick)) ?? 0
    var price = rawPrice
    if tick > 0 && tick.isFinite && tickSize > 0 {
      var ticks = rawPrice / tickSize
      var roundedTicks = Decimal()
      NSDecimalRound(&roundedTicks, &ticks, 0, .up)
      price = roundedTicks * tickSize
    }
    return (Decimal(string: String(position.currentSize)) ?? 0) * price
  }
  private var pnl: Decimal {
    let unrealized = Decimal(string: String(position.unrealizedPnl)) ?? 0
    let entryCost = position.entryCostUSDC.map { Decimal(string: String($0)) ?? 0 }
      ?? ((Decimal(string: String(position.currentValue)) ?? 0) - unrealized)
    return position.redeemable ? unrealized : value - entryCost
  }
  private var won: Bool { position.currentSize == position.currentValue }
  private var badgeColor: Color {
    if scheme == .dark { return won ? RColor.Polymarket.wonDark : RColor.Polymarket.lostDark }
    return won ? RColor.positive : RColor.negative
  }
  private var outcomeColor: Color {
    guard ["yes", "no", "over", "under"].contains(position.outcome.lowercased()) else { return accent }
    return (position.outcomeIndex ?? 0) == 0 ? (scheme == .dark ? RColor.positive : Color.green60) : RColor.Polymarket.outcomeRed
  }

  var body: some View {
    Button(action: onOpen) {
      HStack(spacing: 12) {
        AsyncImage(url: position.icon.flatMap(URL.init(string:))) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
          .frame(width: 28, height: 28).clipShape(RoundedRectangle(cornerRadius: 9))
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 4) {
            if position.redeemable {
              Image(systemName: won ? "checkmark" : "xmark")
                .font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 16, height: 16)
                .background(Circle().fill(badgeColor.shadow(.inner(color: .white.opacity(0.28), radius: 2.5, x: 0, y: 1))))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: scheme == .dark ? 1 : 2 / 3))
            }
            RText((position.market?.groupItemTitle?.isEmpty == false ? position.market?.groupItemTitle : nil) ?? position.outcome, .sub15, weight: .bold, numberOfLines: 1)
            if position.market?.groupItemTitle?.isEmpty == false {
              RText(position.outcome.uppercased(), .mini11, weight: .heavy, color: outcomeColor)
                .padding(.horizontal, 6).frame(height: 18)
                .background(outcomeColor.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(outcomeColor.opacity(0.08), lineWidth: 4 / 3))
                .shadow(color: outcomeColor.opacity(0.24), radius: 12)
            }
            Spacer(minLength: 0)
            if position.redeemable {
              RText(L.t(won ? "predictions.position.won_badge" : "predictions.position.lost_badge"), .mini11, weight: .heavy, color: .white)
                .padding(.horizontal, 5).frame(height: 18)
                .background(Capsule().fill(badgeColor.shadow(.inner(color: .white.opacity(0.28), radius: 2.5, x: 0, y: 1))))
                .overlay(Capsule().strokeBorder((scheme == .dark ? Color.white : Color.black).opacity(0.12), lineWidth: scheme == .dark ? 2 : 2 / 3))
            }
          }
          RText(position.event?.title ?? position.market?.question ?? "", .caption13, weight: .semibold, token: .labelSecondary, numberOfLines: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity)
        VStack(alignment: .trailing, spacing: 12) {
          RText(perpsFormatUSD(value), .sub15, weight: .bold)
          RText("\(pnl > 0 ? "+" : "-") \(perpsFormatUSD(abs(pnl)))", .caption13, weight: .bold, color: pnl > 0 ? RColor.positive : RColor.negative)
        }
      }
      .padding(.leading, 14).frame(height: 66)
      .background(LinearGradient(colors: scheme == .dark ? [accent.opacity(0.14), .clear] : [RColor.surfaceSecondary.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).stroke(LinearGradient(colors: [accent.opacity(scheme == .dark ? 0.06 : 0.02), .clear], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.96))
    .padding(.horizontal, 20)
    .frame(height: 76)
    .task(id: "\(position.tokenId):\(scenePhase):\(position.redeemable)") {
      guard scenePhase == .active && !position.redeemable else { return }
      await livePrices.poll(tokenIDs: [position.tokenId], interval: .seconds(5))
    }
    .task(id: "\(position.eventId):\(position.event?.image ?? position.event?.icon ?? "")") {
      eventColor = await PolymarketRedeemImageColor.card(url: (position.event?.image ?? position.event?.icon).flatMap(URL.init(string:)))
    }
  }
}

// Port of src/components/asset-list/RecyclerAssetList2/index.tsx ActivityIcon
private struct WalletPendingActivityIcon: View {
  let count: Int
  let accent: Color
  @State private var rotation = false

  private var textType: RainbowType {
    if count < 10 { return .sub15 }
    if count < 20 { return RainbowType(size: 12, lineHeight: 16, tracking: 0.54, weight: .heavy) }
    return .mini11
  }

  var body: some View {
    ZStack {
      NavbarTextIcon(icon: "", color: accent)
      Image("TabSpinner").resizable().renderingMode(.template).foregroundStyle(accent)
        .frame(width: 35, height: 35).rotationEffect(.degrees(rotation ? 360 : 0))
      RText("\(count)", textType, weight: .heavy, color: accent, align: .center)
    }
    .frame(width: 36, height: 36)
    .onAppear { withAnimation(.linear(duration: 0.5).repeatForever(autoreverses: false)) { rotation = true } }
  }
}

