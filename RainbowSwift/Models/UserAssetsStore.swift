import Foundation
// createUserAssetsStore.ts:31-41,51-62 and assets/utils.ts:51-95: null results retain existing assets.
// backendNetworksStore.ts:12-16,118-136 supplies build-time networks while the backend refreshes.
// @storesjs/stores getStatus: initial load ends after success or error.

/// Loads Rainbow platform assets for the current account, retaining loaded data on refresh failure.
@MainActor
@Observable
final class UserAssetsStore {
  private var networks: [BackendNetwork]? = try? BackendNetworksClient.bundledNetworks()
  private var networksTask: Task<[BackendNetwork], Error>?
  private var requestID = 0
  private(set) var error: String?

  nonisolated init() {}

  func refresh(app: AppModel) async {
    guard let address = app.account?.address else { return }
    requestID += 1
    let currentRequest = requestID
    error = nil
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
        address: address, currency: NativeCurrency.selected.code, chainIds: availableNetworks.map(\.id)
      )
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
      if let assets {
        let networksByID = Dictionary(availableNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        app.userAssets = assets.map { WalletAsset($0, networks: networksByID) }
      } else if app.userAssets == nil {
        app.userAssets = []
      }
      if let refreshedNetworks = try? await task.value {
        guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
        networks = refreshedNetworks
        networksTask = nil
        if availableNetworks.map(\.id) != refreshedNetworks.map(\.id),
           let updatedAssets = try await PlatformClient().fetchUserAssets(
             address: address, currency: NativeCurrency.selected.code, chainIds: refreshedNetworks.map(\.id)
           ) {
          guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
          let networksByID = Dictionary(refreshedNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
          app.userAssets = updatedAssets.map { WalletAsset($0, networks: networksByID) }
        }
      } else {
        guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
        networksTask = nil
      }
    } catch {
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
      networksTask = nil
      self.error = error.localizedDescription
      if app.userAssets == nil { app.userAssets = [] }
    }
  }
}
