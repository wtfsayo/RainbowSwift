import Foundation

/// Loads Rainbow platform assets for the current account, retaining loaded data on refresh failure.
@MainActor
@Observable
final class UserAssetsStore {
  private var networks: [BackendNetwork]?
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
      let availableNetworks: [BackendNetwork]
      if let networks {
        availableNetworks = networks
      } else {
        let task: Task<[BackendNetwork], Error>
        if let networksTask {
          task = networksTask
        } else {
          task = Task { try await BackendNetworksClient().fetchNetworks() }
          networksTask = task
        }
        do {
          availableNetworks = try await task.value
          networks = availableNetworks
          networksTask = nil
        } catch {
          networksTask = nil
          throw error
        }
      }
      let assets = try await PlatformClient().fetchUserAssets(
        address: address, currency: NativeCurrency.selected.code, chainIds: availableNetworks.map(\.id)
      )
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
      guard let assets else { return }
      let networksByID = Dictionary(availableNetworks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
      app.userAssets = assets.map { WalletAsset($0, networks: networksByID) }
    } catch {
      guard !Task.isCancelled, requestID == currentRequest, app.account?.address == address else { return }
      self.error = error.localizedDescription
    }
  }
}
