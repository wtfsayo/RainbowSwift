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

  func restore(account: Account?) {
    requestID += 1
    cacheKey = nil
    userAssets = account.flatMap {
      WalletDataCache.load([WalletAsset].self, name: "assets", address: $0.address,
        currency: NativeCurrency.selected.code, version: 2)
    }
    userAssetsLoading = userAssets == nil
  }

  func nativeAssetPrice(chainId: Int = 1) -> Double? {
    userAssets?.first { $0.chainId == chainId && $0.isNativeAsset }?.priceUSD
  }
  private(set) var error: String?
  private(set) var networkRefreshError: String?

  init() {}
  static func chainsWithBalance(assets: [WalletAsset], positions: DisplayPositions?) -> [Int] {
    let poolAddresses = Set((positions?.positions ?? []).flatMap {
      ($0.deposits + $0.pools + $0.stakes + $0.borrows + $0.rewards).compactMap { $0.poolAddress?.lowercased() }
    })
    var balances: [Int: Decimal] = [:]
    for asset in assets where !poolAddresses.contains(asset.address.lowercased()) {
      balances[asset.chainId, default: 0] += asset.nativeValue
    }
    return balances.compactMap { $0.value == 0 ? nil : $0.key }
  }


  @MainActor func refresh(app: AppModel) async {
    guard let address = app.account?.address else { return }
    let currency = NativeCurrency.selected.code
    let key = address.lowercased() + "|" + currency.lowercased()
    if cacheKey != key {
      cacheKey = key
      userAssets = WalletDataCache.load([WalletAsset].self, name: "assets", address: address, currency: currency, version: 2)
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
        let assets = try await anvilAssets(address: address)
        guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, TransferNetwork.connectedToAnvil else { return }
        userAssets = assets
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
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
      if let assets {
        let networksByID = Dictionary(availableNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        userAssets = assets.map { WalletAsset($0, networks: networksByID) }
        WalletDataCache.save(userAssets!, name: "assets", address: address, currency: currency, version: 2)
      } else if userAssets == nil {
        userAssets = []
        WalletDataCache.save([WalletAsset](), name: "assets", address: address, currency: currency, version: 2)
      }
      let refreshedNetworks: [BackendNetwork]?
      do {
        refreshedNetworks = try await task.value
      } catch {
        guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
        networkRefreshError = error.localizedDescription
        refreshedNetworks = nil
      }
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
      networksTask = nil
      if let refreshedNetworks {
        networks = refreshedNetworks
        if availableNetworks.map(\.id) != refreshedNetworks.map(\.id),
           let updatedAssets = try await PlatformClient().fetchUserAssets(
             address: address, currency: currency, chainIds: refreshedNetworks.map(\.id)
           ) {
          guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
          let networksByID = Dictionary(refreshedNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
          userAssets = updatedAssets.map { WalletAsset($0, networks: networksByID) }
          WalletDataCache.save(userAssets!, name: "assets", address: address, currency: currency, version: 2)
        }
      }
    } catch {
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address, NativeCurrency.selected.code == currency, !TransferNetwork.connectedToAnvil else { return }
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
