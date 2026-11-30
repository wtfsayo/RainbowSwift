// Port of src/screens/WalletScreen/WalletScreen.tsx
import Foundation
import Observation

// useLiveWalletBalance.ts:14-53: the selected account's live total is shared with ChangeWalletSheet.
@MainActor @Observable final class WalletLiveBalance {
  static let shared = WalletLiveBalance()
  var address: String?
  var currency = ""
  var display: String?
}

@MainActor @Observable
final class WalletDataCoordinator {
  let ethCard = EthCardLoader()
  var ethBadgeURL: URL? = BackendNetworksStore.shared.networks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
  let nftStore = NFTStore()
  let liveTokens = LiveTokenStore.shared
  let balancePositions = PositionsStore()
  let balanceClaimables = ClaimablesStore()
  let perps = PerpsStore.shared
  let polymarket = PolymarketBrowseStore()
  let polymarketWallet = PolymarketStore()
  var summaryBalance: Decimal? = {
    let wallets = AccountStorage.accounts()
    guard let address = WalletDataCache.selectedAddress else { return nil }
    return WalletSummaryClient.cachedBalance(address: address, addresses: wallets.map(\.address), currency: NativeCurrency.selected.code)
  }()
  var summaryKey = (WalletDataCache.selectedAddress ?? "").lowercased() + "|" + NativeCurrency.selected.code.lowercased()
  private var accountGeneration = 0

  func currentSummary(app: AppModel, currency: String) -> Decimal? {
    guard let address = app.account?.address else { return nil }
    let key = address.lowercased() + "|" + currency.lowercased()
    return key == summaryKey ? summaryBalance : WalletSummaryClient.cachedBalance(address: address, addresses: app.wallets.map(\.address), currency: currency)
  }

  func restore(address: String, currency: String) {
    accountGeneration += 1
    balancePositions.restore(address: address, currency: currency)
    perps.restore(address: address)
    polymarketWallet.restoreWallet(owner: address)
    polymarket.restorePositions(address: polymarketWallet.walletAddress)
    balanceClaimables.restore(address: address, currency: currency)
  }

  func pollSummary(app: AppModel, currency: String) async {
    guard let address = app.account?.address else { summaryBalance = nil; return }
    summaryBalance = WalletSummaryClient.cachedBalance(address: address, addresses: app.wallets.map(\.address), currency: currency)
    summaryKey = address.lowercased() + "|" + currency.lowercased()
    while !Task.isCancelled {
      let balance = try? await QueryRetry.run(retries: 10) {
        try await WalletSummaryClient().balance(address: address, addresses: app.wallets.map(\.address), currency: currency)
      }
      guard !Task.isCancelled, app.account?.address == address else { return }
      if let balance {
        summaryBalance = balance
        WalletSummaryClient.saveBalance(balance, address: address, addresses: app.wallets.map(\.address), currency: currency)
      }
      // RN useWalletSummaryStore.ts:58 refreshes stale summaries after two minutes.
      do { try await Task.sleep(for: .seconds(120)) } catch { return }
    }
  }

  func loadSections(app: AppModel, currency: String, currentCurrency: @escaping () -> String) async {
    guard let address = app.account?.address else { return }
    let generation = accountGeneration
    await loadSections(app: app, address: address, currency: currency, currentCurrency: currentCurrency,
                       generation: generation, checkCancellation: true)
  }

  private func loadSections(app: AppModel, address: String, currency: String, currentCurrency: @escaping () -> String,
                            generation: Int, checkCancellation: Bool) async {
    guard let chains = try? await WalletSummaryClient().supportedChains(),
          (!checkCancellation || !Task.isCancelled), accountGeneration == generation,
          app.account?.address == address, currentCurrency() == currency else { return }
    async let positions: Void = { @MainActor in
      guard (!checkCancellation || !Task.isCancelled), accountGeneration == generation, app.account?.address == address, currentCurrency() == currency else { return }
      await balancePositions.load(address: address, currency: currency, chainIds: chains.positions)
    }()
    async let claimables: Void = { @MainActor in
      guard (!checkCancellation || !Task.isCancelled), accountGeneration == generation, app.account?.address == address, currentCurrency() == currency else { return }
      await balanceClaimables.load(address: address, currency: currency, chainIds: chains.all)
    }()
    _ = await (positions, claimables)
  }

  func loadEth() async {
    async let networks = try? BackendNetworksClient().fetchNetworks()
    await ethCard.load()
    if let loadedNetworks = await networks {
      ethBadgeURL = loadedNetworks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
    }
  }

  func loadFeatures(app: AppModel) async {
    await app.assetStore.refresh(account: { app.account })
    // RN useWalletSectionsData.ts:62-63 hides the perps/polymarket sections in tests (WalletView gates those), but
    // useLiveWalletBalance.ts:22-49 still adds both account values to the total, so their stores load regardless.
    if let address = app.account?.address {
      await perps.refreshMarkets()
      await perps.refresh(address: address)
      await polymarketWallet.loadWallet(owner: address)
      await polymarket.loadPositions(address: polymarketWallet.walletAddress)
    }
  }

  func refreshAll(app: AppModel, currency: String, currentCurrency: @escaping () -> String) async {
    // RN useRefreshAccountData.ts:22-23,34-35 keeps pull-to-refresh visible for at least 1250ms.
    async let minimum: Void = { do { try await Task.sleep(for: .milliseconds(1250)) } catch {} }()
    async let assets: Void = app.assetStore.refresh(account: { app.account })
    // RN useRefreshAccountData.ts:25-45 does not invalidate EthCard.tsx:40's external-token query.
    async let walletInfo: Void = app.refreshWalletInfo()
    async let networks = try? BackendNetworksClient().fetchNetworks()
    if let address = app.account?.address {
      let generation = accountGeneration
      let addresses = app.wallets.map(\.address)
      Task { await nftStore.refreshTokenPreferences(address: address) }
      Task {
        if let balance = try? await WalletSummaryClient().balance(address: address, addresses: addresses, currency: currency),
           accountGeneration == generation, app.account?.address == address, currentCurrency() == currency {
          summaryBalance = balance
          WalletSummaryClient.saveBalance(balance, address: address, addresses: addresses, currency: currency)
        }
      }
      async let nfts: Void = nftStore.load(address: address, staleTime: 5)
      // RN useRefreshAccountData.ts:37-40 refreshes both stores unconditionally.
      async let perpRefresh: Void = perps.refresh(address: address)
      async let marketRefresh: Void = {
        await polymarketWallet.loadWallet(owner: address)
        await polymarket.loadPositions(address: polymarketWallet.walletAddress)
      }()
      async let sectionRefresh: Void = loadSections(app: app, address: address, currency: currency,
                                                   currentCurrency: currentCurrency, generation: generation,
                                                   checkCancellation: false)
      _ = await (nfts, perpRefresh, marketRefresh, sectionRefresh)
    }
    if let loadedNetworks = await networks {
      ethBadgeURL = loadedNetworks.first { $0.id == 1 }?.icons?.badgeURL.flatMap(URL.init(string:))
    }
    _ = await (minimum, assets, walletInfo)
    await app.refreshWalletInfo(useCachedENS: true)
  }
}
