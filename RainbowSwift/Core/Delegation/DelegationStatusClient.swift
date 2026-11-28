// Port of @rainbow-me/sdk dist/index.js:38-125,128-167 and src/features/delegation/utils/featureFlags.ts.
import Foundation

struct DelegationStatus: Decodable {
  struct Contract: Decodable { let address: String; let name: String? }
  struct Current: Decodable { let contract: Contract? }
  struct Revoke: Decodable { let reason: String?; let current: Contract? }
  struct Updates: Decodable { let reason: String?; let latest: Contract? }

  let delegationStatus: String
  let current: Current?
  let revoke: Revoke?
  let updates: Updates?

  var isActive: Bool { DelegationStatusKind.hasActiveDelegation(delegationStatus) }
  var contractAddress: String? { revoke?.current?.address ?? current?.contract?.address }
}

struct DelegationStatusClient {
  struct WalletSnapshot {
    var delegations: [WalletDelegation] = []
    var refreshError: Error?
  }

  private struct WalletResponse: Decodable { let result: [String: DelegationStatus] }
  private struct NetworkResponse: Decodable { let result: DelegationStatus? }
  var platform = PlatformClient()

  private actor OptimisticUpdates {
    static let shared = OptimisticUpdates()
    struct Entry { let status: DelegationStatus; let expiry: ContinuousClock.Instant }
    var entries: [String: [Int: Entry]] = [:]
    var cached: [String: [Int: DelegationStatus]] = [:]
    var observers: [String: [UUID: AsyncStream<Void>.Continuation]] = [:]

    func refreshSignals(address: String) -> AsyncStream<Void> {
      let address = address.lowercased()
      let id = UUID()
      return AsyncStream { continuation in
        observers[address, default: [:]][id] = continuation
        continuation.yield(())
        let timer = Task {
          while !Task.isCancelled {
            // RN SDK useFreshDelegationStatus (ViewWalletDelegations.tsx).
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            continuation.yield(())
          }
        }
        continuation.onTermination = { [weak self] _ in
          timer.cancel()
          Task { await self?.removeObserver(address: address, id: id) }
        }
      }
    }

    private func removeObserver(address: String, id: UUID) {
      observers[address]?[id] = nil
      if observers[address]?.isEmpty == true { observers[address] = nil }
    }

    func set(address: String, chainId: Int, contract: String?) {
      let address = address.lowercased()
      let status = DelegationStatus(delegationStatus: contract == nil ? DelegationStatusKind.notDelegated : DelegationStatusKind.rainbow,
        current: contract.map { .init(contract: .init(address: $0, name: "Rainbow Calibur")) }, revoke: nil,
        updates: contract == nil ? .init(reason: "UPDATE_REASON_RAINBOW_ONBOARDING", latest: cached[address]?[chainId]?.updates?.latest) : nil)
      entries[address, default: [:]][chainId] = Entry(status: status, expiry: .now.advanced(by: .seconds(120)))
      cached[address, default: [:]][chainId] = status
      for observer in observers[address]?.values ?? Dictionary<UUID, AsyncStream<Void>.Continuation>().values {
        observer.yield(())
      }
    }

    func merge(address: String, result: [Int: DelegationStatus], chainId: Int? = nil) -> [Int: DelegationStatus] {
      let address = address.lowercased()
      var merged = cached[address] ?? [:]
      for (id, entry) in entries[address] ?? [:] where entry.expiry <= .now {
        entries[address]?[id] = nil
      }
      for (id, status) in result {
        if let entry = entries[address]?[id], status.delegationStatus != entry.status.delegationStatus { continue }
        entries[address]?[id] = nil
        merged[id] = status
      }
      if entries[address]?.isEmpty == true { entries[address] = nil }
      cached[address] = merged
      if let chainId { return merged.filter { $0.key == chainId } }
      return merged
    }
  }

  static func record(address: String, chainId: Int, contract: String?) async {
    await OptimisticUpdates.shared.set(address: address, chainId: chainId, contract: contract)
  }

  static func walletSnapshots(address: String, initial: WalletSnapshot,
                              load: @escaping (String) async throws -> [WalletDelegation]) -> AsyncStream<WalletSnapshot> {
    AsyncStream { continuation in
      let task = Task {
        var snapshot = initial
        let signals = await OptimisticUpdates.shared.refreshSignals(address: address)
        for await _ in signals {
          do {
            let delegations = try await load(address)
            guard !Task.isCancelled else { break }
            snapshot = WalletSnapshot(delegations: delegations)
          } catch {
            guard !Task.isCancelled else { break }
            snapshot.refreshError = error
          }
          continuation.yield(snapshot)
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // SDK src/contract/delegationIndicator.ts:3556-3568.
  static func delegatedContract(runtimeCode: String?) -> String? {
    guard let code = runtimeCode?.lowercased(), code.utf8.count == 48, code.hasPrefix("0xef0100") else { return nil }
    let address = "0x" + String(code.dropFirst(8))
    guard AddressValidation.looksLikeAddress(address) else { return nil }
    return AddressValidation.checksumAddress(address)
  }

  static func enabled(remoteConfig: RemoteConfigStore) -> Bool {
    ExperimentalFlags.isOn(.delegation) || remoteConfig.bool("delegation_enabled")
  }

  func wallet(address: String) async throws -> [Int: DelegationStatus] {
    guard AddressValidation.isValidAddress(address) else { throw WalletError.invalidAddress }
    let response: WalletResponse = try await platform.get("/wallets/delegation/WalletStatus", query: [URLQueryItem(name: "address", value: address)])
    var result: [Int: DelegationStatus] = [:]
    for (chain, status) in response.result {
      guard let chainId = Int(chain) else { continue }
      result[chainId] = status
    }
    return await OptimisticUpdates.shared.merge(address: address, result: result)
  }

  func network(address: String, chainId: Int) async throws -> DelegationStatus? {
    guard AddressValidation.isValidAddress(address), chainId > 0 else { throw WalletError.invalidAddress }
    let response: NetworkResponse = try await platform.get("/wallets/delegation/NetworkStatus", query: [
      URLQueryItem(name: "address", value: address), URLQueryItem(name: "chainId", value: String(chainId))
    ])
    guard let status = response.result else { return nil }
    return await OptimisticUpdates.shared.merge(address: address, result: [chainId: status], chainId: chainId)[chainId]
  }
}
