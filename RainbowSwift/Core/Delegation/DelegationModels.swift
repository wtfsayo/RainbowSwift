// Port of src/features/delegation/types/revokeReason.ts
// Port of src/features/delegation/{types/revokeReason.ts,utils/status.ts,utils/featureFlags.ts,utils/willDelegate.ts:227-240,
// hooks/useShouldRevokeDelegation.ts} and the SDK pieces they read (@rainbow-me/sdk dist/index.js:42-67,6933-6954).
import SwiftUI
import UIKit

extension Preference where Value == [String] {
  static var delegationDisabledAddresses: Self { Self(key: "delegationStatus.disabledAddresses", defaultValue: []) }
}

enum DelegationProtocol {
  static let implementation = "0x612373D7003d694220f7800EeaF8E3924c0951D3"
  static let chains: Set<Int> = [1, 8453, 10, 42161, 137, 56, 747474, 57073, 130, 42220, 100, 80094, 143, 4663, 5042, 99901]
  static let runtimeHash = "ff0357b543bbb94845b6791a8becac5e87d467814f86538a62649c877227d631"
  static let namespace = "Uniswap.Calibur.1.0.0"
  static let name = "Calibur"
  static let version = "1.0.0"
}

// MARK: - RevokeReason (types/revokeReason.ts:1-21)

/// Why a revoke panel is shown; decides the copy and accent (RevokeDelegationPanel.tsx:64-119).
enum DelegationRevokeReason: String {
  // User-triggered
  /// Toggle off Smart Wallet — revokes all chains.
  case disableSmartWallet = "disable_smart_wallet"
  /// Disable a single Rainbow-delegated chain.
  case disableSingleNetwork = "disable_single_network"
  /// Disable a third-party delegated chain.
  case disableThirdParty = "disable_third_party"
  // Backend-triggered (shouldRevokeDelegation())
  /// Contract has a known exploit.
  case alertVulnerability = "alert_vulnerability"
  /// Contract has a known bug.
  case alertBug = "alert_bug"
  /// Unrecognized revoke reason from backend.
  case alertUnrecognized = "alert_unrecognized"
  /// Catch-all for unspecified backend revoke signals.
  case alertUnspecified = "alert_unspecified"
}

// MARK: - DelegationWithChainId (SDK stores/transform.ts statusToChainDelegationState, dist/index.js:100-118,554-565)

/// One chain's delegation state. `delegationStatus` keeps the backend's raw string, like the SDK type.
struct WalletDelegation: Identifiable, Hashable, Encodable {
  let chainId: Int
  let delegationStatus: String
  let revokeReason: String?
  let revokeAddress: String?
  let updateReason: String?
  let currentContract: String?
  let currentContractName: String?
  let latestContract: String?

  var id: Int { chainId }

  /// statusToChainDelegationState: addresses are checksummed (viem `getAddress`).
  init(chainId: Int, status: DelegationStatus) {
    func checksummed(_ address: String?) -> String? {
      guard let address, AddressValidation.isValidAddress(address) else { return nil }
      return AddressValidation.checksumAddress(address)
    }
    self.chainId = chainId
    delegationStatus = status.delegationStatus
    revokeReason = status.revoke?.reason
    revokeAddress = checksummed(status.revoke?.current?.address)
    updateReason = status.updates?.reason
    currentContract = checksummed(status.current?.contract?.address)
    currentContractName = status.current?.contract?.name
    latestContract = checksummed(status.updates?.latest?.address)
  }

  private enum CodingKeys: String, CodingKey {
    case chainId, delegationStatus, revokeReason, revokeAddress, updateReason, currentContract, currentContractName, latestContract
  }

  /// `JSON.stringify` writes unset fields as `null`; the dev "Show Chain State" alert prints this.
  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(delegationStatus, forKey: .delegationStatus)
    try container.encode(revokeReason, forKey: .revokeReason)
    try container.encode(revokeAddress, forKey: .revokeAddress)
    try container.encode(updateReason, forKey: .updateReason)
    try container.encode(currentContract, forKey: .currentContract)
    try container.encode(currentContractName, forKey: .currentContractName)
    try container.encode(latestContract, forKey: .latestContract)
    try container.encode(chainId, forKey: .chainId)
  }

  /// useDelegations / getActiveDelegations / selectActiveDelegations: only chains with an active delegation, ascending by
  /// chain id (JS integer-key order).
  static func active(from statuses: [Int: DelegationStatus]) -> [WalletDelegation] {
    statuses.keys.sorted().compactMap { chainId in
      guard let status = statuses[chainId], status.isActive else { return nil }
      return WalletDelegation(chainId: chainId, status: status)
    }
  }

  /// `useDelegations(address)` data: the wallet status endpoint, filtered to active delegations.
  static func loadActive(address: String) async throws -> [WalletDelegation] {
    active(from: try await DelegationStatusClient().wallet(address: address))
  }
}

// MARK: - utils/status.ts

enum DelegationStatusKind {
  static let notDelegated = "DELEGATION_STATUS_NOT_DELEGATED"
  static let rainbow = "DELEGATION_STATUS_RAINBOW_DELEGATED"
  static let thirdParty = "DELEGATION_STATUS_THIRD_PARTY_DELEGATED"

  static func isRainbowDelegated(_ status: String?) -> Bool { status == rainbow }
  static func isThirdPartyDelegated(_ status: String?) -> Bool { status == thirdParty }
  static func hasActiveDelegation(_ status: String?) -> Bool { isRainbowDelegated(status) || isThirdPartyDelegated(status) }
}

extension WalletDelegation {
  var isRainbowDelegated: Bool { DelegationStatusKind.isRainbowDelegated(delegationStatus) }
  var isThirdPartyDelegated: Bool { DelegationStatusKind.isThirdPartyDelegated(delegationStatus) }
  var hasActiveDelegation: Bool { DelegationStatusKind.hasActiveDelegation(delegationStatus) }
}

// MARK: - REVOKE_DELEGATION_PANEL route params (navigation/types.ts:740)

/// One chain to revoke. `contractAddress` is set by `useShouldRevokeDelegation` and omitted by the wallet screen.
struct DelegationToRevoke: Hashable {
  let chainId: Int
  var contractAddress: String?
}

/// Params of `Routes.REVOKE_DELEGATION_PANEL`. Present with
/// `.fullScreenCover(item:) { RevokeDelegationPanel(request: $0, ...).presentationBackground(.clear) }`.
struct RevokeDelegationRequest: Identifiable {
  let id = UUID()
  let account: Account
  let delegationsToRevoke: [DelegationToRevoke]
  var revokeReason: DelegationRevokeReason = .alertUnspecified
  /// Runs 2 s after every delegation was revoked, just before the panel dismisses (RevokeDelegationPanel.tsx:51,236-239).
  var onSuccess: (@MainActor () -> Void)?
}

// MARK: - Gates

/// Feature flags and wallet gates for delegation UI.
enum DelegationGates {

  /// utils/willDelegate.ts:238-240 `canUseDelegatedWallet`: the wallet must exist and be neither hardware (bluetooth)
  /// nor read-only.
  static func canUseDelegatedWallet(_ wallet: Account?) -> Bool {
    guard let wallet else { return false }
    return wallet.ledgerDeviceID == nil && !wallet.isReadOnly
  }

  /// utils/willDelegate.ts:227-236 `useWillExecuteDelegation` after the SDK result: enabled flag and wallet gate first,
  /// then the SDK's `useWillDelegate` answer.
  static func willExecuteDelegation(delegationEnabled: Bool, wallet: Account?, sdkWillDelegate: Bool) -> Bool {
    delegationEnabled && canUseDelegatedWallet(wallet) && sdkWillDelegate
  }
}

// MARK: - shouldRevoke (SDK shouldRevokeDelegation, dist/index.js:6933-6954)

enum DelegationRevokeCheck {
  struct Revoke: Equatable {
    let address: String
    let chainId: Int
  }

  private static let revokingReasons: Set<String> = ["REVOKE_REASON_VULNERABILITY", "REVOKE_REASON_BUG", "REVOKE_REASON_UNSPECIFIED"]

  /// Rainbow-delegated chains whose revoke reason is VULNERABILITY / BUG / UNSPECIFIED and that report a revoke address,
  /// ascending by chain id.
  static func revokes(from statuses: [Int: DelegationStatus]) -> [Revoke] {
    statuses.keys.sorted().compactMap { chainId in
      guard let status = statuses[chainId], DelegationStatusKind.isRainbowDelegated(status.delegationStatus),
            let reason = status.revoke?.reason, revokingReasons.contains(reason),
            let address = status.revoke?.current?.address, AddressValidation.isValidAddress(address) else { return nil }
      return Revoke(address: AddressValidation.checksumAddress(address), chainId: chainId)
    }
  }

  /// `delegation.shouldRevoke({ address })`.
  static func revokes(address: String) async throws -> [Revoke] {
    guard !address.isEmpty else { return [] }
    return revokes(from: try await DelegationStatusClient().wallet(address: address))
  }
}

// MARK: - hooks/useShouldRevokeDelegation.ts

private struct ShouldRevokeDelegationModifier: ViewModifier {
  @Environment(RemoteConfigStore.self) private var remoteConfig
  let account: Account?
  let present: (RevokeDelegationRequest) -> Void

  private struct Key: Hashable {
    let address: String
    let enabled: Bool
    let readOnly: Bool
    let hardware: Bool
  }

  func body(content: Content) -> some View {
    let key = Key(address: account?.address ?? "", enabled: DelegationStatusClient.enabled(remoteConfig: remoteConfig),
                  readOnly: account?.isReadOnly ?? false, hardware: account?.ledgerDeviceID != nil)
    content.task(id: key) { @MainActor in
      // Hardware wallets are not supported for delegation (useShouldRevokeDelegation.ts:80-83).
      guard let account, !key.address.isEmpty, !key.readOnly, !key.hardware, key.enabled else { return }
      // An unhandled promise rejection in RN: a failed check just never shows the panel.
      guard let revokes = try? await DelegationRevokeCheck.revokes(address: account.address), !revokes.isEmpty,
            !Task.isCancelled else { return }
      present(RevokeDelegationRequest(
        account: account,
        delegationsToRevoke: revokes.map { DelegationToRevoke(chainId: $0.chainId, contractAddress: $0.address) },
        // TODO in RN: map per-revoke reason once the SDK exposes it per Revoke entry.
        revokeReason: .alertUnspecified
      ))
    }
  }
}

extension View {
  /// `useShouldRevokeDelegation()`: whenever the account address, the delegation flag or the wallet type changes, asks the
  /// backend whether any delegation must be revoked and calls `present` with the panel request. Attach once, on the
  /// view that hosts the app-level cover (RN calls the hook from the wallet root).
  func shouldRevokeDelegation(account: Account?, present: @escaping (RevokeDelegationRequest) -> Void) -> some View {
    modifier(ShouldRevokeDelegationModifier(account: account, present: present))
  }
}

// MARK: - formatAddressForDisplay (features/address/core/formatAddress.ts:8-23)

enum DelegationAddressFormat {
  /// Names are kept; literal addresses become `0x12345678...abcd` (first 10, last 4).
  static func display(_ text: String) -> String {
    if AddressValidation.getNameService(text) != nil { return text }
    guard !text.isEmpty else { return "" }
    return String(text.prefix(10)) + "..." + String(text.suffix(4))
  }
}
// MARK: - Statuses (RevokeDelegationPanel.tsx:32-39)

enum RevokeStatus {
  case notReady          // preparing the data necessary to revoke
  case ready             // ready to revoke state
  case revoking          // user has pressed the revoke button
  case pending           // revoke has been submitted but we don't have a tx hash
  case success           // revoke has been submitted and we have a tx hash
  case recoverableError  // revoke or auth has failed, can try again
  case unrecoverableError // revoke has failed, unrecoverable error
}

// MARK: - Service boundaries

/// `delegation.revoke` for one chain: signs the zero-address EIP-7702 authorization, pays gas from the wallet, uses the next
/// pending nonce, and retries with a 96_000 gas limit when only the intrinsic-gas estimate fails (RN `REVOKE_ESTIMATE_FALLBACK_GAS_LIMIT`,
/// :52,208-239). Fees are decimal wei strings. Returns the transaction hash. Throws when the wallet is not a software signer.
/// Wire with `DelegationExecutionRevokeService` (DelegationLiveServices.swift).
protocol DelegationRevokeService {
  @MainActor func revoke(account: Account, chainId: Int, maxFeePerGas: String, maxPriorityFeePerGas: String) async throws -> String
}

/// `selectedGasFee` of `useGas` for one chain.
struct DelegationGasQuote: Equatable {
  /// `selectedGasFee.gasFee.estimatedFee.native.value.amount` in the native currency; nil while it is not finite.
  let estimatedFeeNative: Double?
  /// `getRevokeTransactionGasOptions` (:121-131): present only for EIP-1559 fees, `maxFeePerGas = maxBaseFee + tip`, wei.
  let eip1559: (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal)?

  static func == (lhs: DelegationGasQuote, rhs: DelegationGasQuote) -> Bool {
    lhs.estimatedFeeNative == rhs.estimatedFeeNative && lhs.eip1559?.maxFeePerGas == rhs.eip1559?.maxFeePerGas
      && lhs.eip1559?.maxPriorityFeePerGas == rhs.eip1559?.maxPriorityFeePerGas
  }
}

/// `startPollingGasFees(chainId)` / `stopPollingGasFees()`: the stream polls while it is being iterated and stops when the
/// consuming task is cancelled. Each element is the new `selectedGasFee`.
protocol DelegationGasSource {
  func quotes(chainId: Int) -> AsyncStream<DelegationGasQuote>
}

enum DelegationRevokeError: LocalizedError {
  case gasOptionsTimeout
  var errorDescription: String? { "Timed out waiting for revoke gas options" }
}

// MARK: - State holder (the component's refs and state)

@MainActor @Observable
final class RevokeDelegationModel {
  nonisolated static let successDelay: Duration = .milliseconds(2000)        // REVOKE_SUCCESS_DELAY_MS
  nonisolated static let gasWaitTimeout: Duration = .milliseconds(15_000)    // REVOKE_GAS_WAIT_TIMEOUT_MS

  let request: RevokeDelegationRequest
  private(set) var status: RevokeStatus = .ready
  /// `pendingDelegationsRef`: shrinks to the failed ones after a partial failure so "Try Again" only retries those.
  private(set) var pending: [DelegationToRevoke]
  private(set) var latestGas: (chainId: Int, quote: DelegationGasQuote)?
  private var activeChainId: Int?
  @ObservationIgnored private var gasWaiters: [UUID: AsyncStream<(chainId: Int, quote: DelegationGasQuote)>.Continuation] = [:]
  @ObservationIgnored private let service: any DelegationRevokeService
  @ObservationIgnored private let gas: any DelegationGasSource

  init(request: RevokeDelegationRequest, service: any DelegationRevokeService, gas: any DelegationGasSource) {
    self.request = request
    self.service = service
    self.gas = gas
    pending = request.delegationsToRevoke
  }

  var chainId: Int? { activeChainId ?? pending.first?.chainId }

  /// useEffect: start polling for the current chain, stop on change / unmount (:158-165). Call from `.task(id: chainId)`.
  func observeGas(chainId: Int) async {
    for await quote in gas.quotes(chainId: chainId) {
      if Task.isCancelled { return }
      latestGas = (chainId, quote)
      for waiter in gasWaiters.values { waiter.yield((chainId, quote)) }
    }
  }

  /// waitForRevokeGasOptions (:133-178).
  private func waitForGasOptions(chainId: Int) async throws -> (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal) {
    if let latestGas, latestGas.chainId == chainId, let options = latestGas.quote.eip1559 { return options }
    let id = UUID()
    let stream = AsyncStream<(chainId: Int, quote: DelegationGasQuote)> { continuation in
      gasWaiters[id] = continuation
      continuation.onTermination = { [weak self] _ in
        Task { @MainActor in self?.gasWaiters[id] = nil }
      }
    }
    return try await withThrowingTaskGroup(of: (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal).self) { group in
      group.addTask {
        for await (observedChain, quote) in stream where observedChain == chainId {
          if let options = quote.eip1559 { return options }
        }
        throw DelegationRevokeError.gasOptionsTimeout
      }
      group.addTask {
        // RN features/delegation/screens/RevokeDelegationPanel.tsx:164-167.
        try await Task.sleep(for: Self.gasWaitTimeout)
        throw DelegationRevokeError.gasOptionsTimeout
      }
      defer { group.cancelAll() }
      guard let first = try await group.next() else { throw DelegationRevokeError.gasOptionsTimeout }
      return first
    }
  }

  private static func wei(_ value: Decimal) -> String {
    AmountFormatting.plainString(AmountFormatting.round(value, places: 0))
  }

  /// handleRevoke (:196-258).
  func revoke(goBack: @escaping () -> Void) async {
    let snapshot = pending
    if snapshot.isEmpty {
      goBack()
      return
    }
    status = .revoking

    var failed: [DelegationToRevoke] = []
    for item in snapshot {
      do {
        activeChainId = item.chainId
        let options = try await waitForGasOptions(chainId: item.chainId)
        let hash = try await service.revoke(
          account: request.account, chainId: item.chainId,
          maxFeePerGas: Self.wei(options.maxFeePerGas), maxPriorityFeePerGas: Self.wei(options.maxPriorityFeePerGas))
        Log.info("Delegation removed successfully hash=\(hash) chainId=\(item.chainId)")
      } catch {
        failed.append(item)
        Log.error("Failed to revoke delegation chainId=\(item.chainId) message=\(error.localizedDescription)")
      }
    }
    activeChainId = nil

    if !failed.isEmpty {
      pending = failed
      UINotificationFeedbackGenerator().notificationOccurred(.error)
      status = .recoverableError
      return
    }

    UINotificationFeedbackGenerator().notificationOccurred(.success)
    status = .success

    let onSuccess = request.onSuccess
    Task { @MainActor in
      // RN features/delegation/screens/RevokeDelegationPanel.tsx:317-320.
      try? await Task.sleep(for: Self.successDelay)
      onSuccess?()
      goBack()
    }
  }
}
