import Foundation
// createUserAssetsStore.ts:31-41,51-62 and assets/utils.ts:51-95: null results retain existing assets.
// backendNetworksStore.ts:12-16,118-136 supplies build-time networks while the backend refreshes.
// @storesjs/stores getStatus: initial load ends after success or error.

/// Loads Rainbow platform assets for the current account, retaining loaded data on refresh failure.
@Observable
final class UserAssetsStore {
  private var networks: [BackendNetwork]? = BackendNetworksStore.currentNetworks
  private var networksTask: Task<[BackendNetwork], Error>?
  private var requestID = 0
  private var cacheKey: String?
  private(set) var userAssets: [WalletAsset]?
  private(set) var userAssetsLoading = true

  private struct ChainBalance: Codable {
    let chainID: Int
    var value: Decimal
  }
  private var chainBalances: [ChainBalance] = []
  // createUserAssetsStore.ts:64-68 exposes the persisted balance-sorted chain IDs.
  var balanceSortedChainIDs: [Int] { chainBalances.map(\.chainID) }

  func restore(account: Account?) {
    requestID += 1
    cacheKey = nil
    let currency = NativeCurrency.selected.code
    userAssets = account.flatMap { loadCachedAssets(address: $0.address, currency: currency) }
    chainBalances = account.flatMap { loadChainBalances(address: $0.address, currency: currency) } ?? []
    if let account, chainBalances.isEmpty {
      if let assets = userAssets {
        updateChainBalances(assets: assets, address: account.address, currency: currency)
      } else {
        includeSupportedChains()
      }
    }
    userAssetsLoading = userAssets == nil
  }
  // assets/utils.ts:58-59,84 filters platform results, but not Anvil's testnet assets.
  private func loadCachedAssets(address: String, currency: String) -> [WalletAsset]? {
    WalletDataCache.load([WalletAsset].self, name: "assets", address: address, currency: currency, version: 2)
      .map { assets in TransferNetwork.connectedToAnvil ? assets : assets.filter { $0.amount > 0 } }
  }

  private func loadChainBalances(address: String, currency: String) -> [ChainBalance]? {
    WalletDataCache.load([ChainBalance].self, name: "asset-chain-balances", address: address, currency: currency, version: 1)
  }

  // A restored or not-yet-populated asset query must still expose supported chains.
  private func includeSupportedChains() {
    var known = Set(chainBalances.map(\.chainID))
    for network in BackendNetworksStore.currentNetworks where known.insert(network.id).inserted {
      chainBalances.append(ChainBalance(chainID: network.id, value: 0))
    }
  }

  // assets/utils.ts:182-206 includes asset chains and all supported chains, retaining
  // insertion order for equal balances; persistence.ts:21-26 saves that snapshot.
  private func updateChainBalances(assets: [WalletAsset], address: String, currency: String) {
    let orderedAssets = assets.enumerated().sorted {
      $0.element.nativeValue == $1.element.nativeValue
        ? $0.offset < $1.offset : $0.element.nativeValue > $1.element.nativeValue
    }
    var balances: [Int: Decimal] = [:]
    var order: [Int] = []
    for entry in orderedAssets {
      let asset = entry.element
      if balances[asset.chainId] == nil { order.append(asset.chainId) }
      balances[asset.chainId, default: 0] += asset.nativeValue
    }
    for network in BackendNetworksStore.currentNetworks where balances[network.id] == nil {
      balances[network.id] = 0
      order.append(network.id)
    }
    chainBalances = order.enumerated().sorted {
      let left = balances[$0.element]!, right = balances[$1.element]!
      return left == right ? $0.offset < $1.offset : left > right
    }.map { ChainBalance(chainID: $0.element, value: balances[$0.element]!) }
    WalletDataCache.save(chainBalances, name: "asset-chain-balances", address: address, currency: currency, version: 1)
  }


  func nativeAssetPrice(chainId: Int = 1) -> Double? {
    userAssets?.first { $0.chainId == chainId && $0.isNativeAsset }?.priceUSD
  }
  private(set) var error: String?
  private(set) var networkRefreshError: String?

  init() {}


  @MainActor func refresh(account: () -> Account?) async {
    guard let address = account()?.address else { return }
    let currency = NativeCurrency.selected.code
    let key = address.lowercased() + "|" + currency.lowercased() + "|" + String(TransferNetwork.connectedToAnvil)
    if cacheKey != key {
      cacheKey = key
      userAssets = loadCachedAssets(address: address, currency: currency)
      chainBalances = loadChainBalances(address: address, currency: currency) ?? []
      if chainBalances.isEmpty {
        if let assets = userAssets {
          updateChainBalances(assets: assets, address: address, currency: currency)
        } else {
          includeSupportedChains()
        }
      }
    }
    requestID += 1
    let currentRequest = requestID
    if userAssets == nil { userAssetsLoading = true }
    defer { if requestID == currentRequest { userAssetsLoading = false } }
    error = nil
    networkRefreshError = nil
    // RN resources/assets/anvilAssets.ts:22-24 loads Anvil assets separately.
    if TransferNetwork.connectedToAnvil {
      do {
        // assets/utils.ts:31-48 and anvilAssets.ts:95-118 retain zero-balance token rows.
        let assets = try await anvilAssets(address: address)
        guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, TransferNetwork.connectedToAnvil else { return }
        userAssets = assets
        updateChainBalances(assets: assets, address: address, currency: currency)
        WalletDataCache.save(assets, name: "assets", address: address, currency: currency, version: 2)
      } catch {
        guard requestID == currentRequest else { return }
        self.error = error.localizedDescription
      }
      return
    }
    do {
      let task: Task<[BackendNetwork], Error>
      if let networksTask {
        task = networksTask
      } else {
        task = Task { [weak self] in
          let refreshed = try await BackendNetworksClient().fetchNetworks()
          self?.networks = refreshed
          return refreshed
        }
        networksTask = task
      }
      let availableNetworks: [BackendNetwork]
      if let networks {
        availableNetworks = networks
      } else {
        availableNetworks = try await task.value
      }
      let assets = try await PlatformClient().fetchUserAssets(
        address: address, currency: currency, chainIds: availableNetworks.map(\.id)
      )
      guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
      if let assets {
        let networksByID = Dictionary(availableNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        userAssets = assets.map { WalletAsset($0, networks: networksByID) }
        updateChainBalances(assets: userAssets!, address: address, currency: currency)
        WalletDataCache.save(userAssets!, name: "assets", address: address, currency: currency, version: 2)
      } else if userAssets == nil {
        userAssets = []
        WalletDataCache.save([WalletAsset](), name: "assets", address: address, currency: currency, version: 2)
      }
      let refreshedNetworks: [BackendNetwork]?
      do {
        refreshedNetworks = try await task.value
      } catch {
        guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
        networkRefreshError = error.localizedDescription
        refreshedNetworks = nil
      }
      guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
      networksTask = nil
      if let refreshedNetworks {
        networks = refreshedNetworks
        if availableNetworks.map(\.id) != refreshedNetworks.map(\.id),
           let updatedAssets = try await PlatformClient().fetchUserAssets(
             address: address, currency: currency, chainIds: refreshedNetworks.map(\.id)
           ) {
          guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
          let networksByID = Dictionary(refreshedNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
          userAssets = updatedAssets.map { WalletAsset($0, networks: networksByID) }
          updateChainBalances(assets: userAssets!, address: address, currency: currency)
          WalletDataCache.save(userAssets!, name: "assets", address: address, currency: currency, version: 2)
        }
      }
    } catch {
      guard !Task.isCancelled, requestID == currentRequest, account()?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
      networksTask = nil
      self.error = error.localizedDescription
      if userAssets == nil {
        userAssets = []
        WalletDataCache.save([WalletAsset](), name: "assets", address: address, currency: currency, version: 2)
      }
    }
  }

  // testnet-assets-by-chain.ts:13-210 and anvilAssets.ts:45-67.
  @MainActor private func anvilAssets(address: String) async throws -> [WalletAsset] {
    let rpc = TransferNetwork.mainnet.rpc
    let entries: [(String, String, String, String, String, Double, Double)] = [
      (EthereumAssetMetadata.address, EthereumAssetMetadata.name, EthereumAssetMetadata.symbol, EthereumAssetMetadata.iconURL, "#808088", 2590.2, -4.586615622469276),
      ("0x6b175474e89094c44da98b954eedeac495271d0f", "Dai", "DAI", "https://rainbowme-res.cloudinary.com/image/upload/v1668633496/assets/ethereum/0x6b175474e89094c44da98b954eedeac495271d0f.png", "#F0B340", 1, 0),
      ("0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2", "Wrapped Ether", "WETH", "https://rainbowme-res.cloudinary.com/image/upload/v1668633499/assets/ethereum/0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2.png", "#808088", 2590.2, -4.586615622469276),
    ]
    let networks = Dictionary((self.networks ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let paddedAddress = String(repeating: "0", count: 24) + address.dropFirst(2).lowercased()
    async let ethBalance = rpc.balance(address: address)
    async let daiBalance = rpc.ethCall(to: entries[1].0, data: "0x70a08231" + paddedAddress)
    async let wethBalance = rpc.ethCall(to: entries[2].0, data: "0x70a08231" + paddedAddress)
    let (eth, daiHex, wethHex) = try await (ethBalance, daiBalance, wethBalance)
    guard let dai = Decimal(hexQuantity: daiHex), let weth = Decimal(hexQuantity: wethHex) else {
      throw RPCError.badResponse
    }
    let balances = [eth, dai, weth]
    var result: [WalletAsset] = []
    for ((token, name, symbol, icon, color, price, change), raw) in zip(entries, balances) {
      let asset = PlatformAsset(address: token, chainId: LossyInt(1), name: name, symbol: symbol, decimals: 18,
        type: nil, iconUrl: icon, network: "mainnet", verified: nil, transferable: nil, probableSpam: nil,
        mainnetAddress: token, colors: .init(primary: color, fallback: nil, shadow: nil),
        price: .init(value: price, changedAt: nil, relativeChange24h: change), networks: nil)
      result.append(WalletAsset(UserAsset(asset: asset, quantity: AmountFormatting.plainString(raw), updatedAt: nil, value: "0", smallBalance: false), networks: networks))
    }
    return result
  }
}
