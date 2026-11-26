// Port of src/features/delegation/types/revokeReason.ts
// Port of src/features/delegation/{types/revokeReason.ts,utils/status.ts,utils/featureFlags.ts,utils/willDelegate.ts:227-240,
// hooks/useShouldRevokeDelegation.ts} and the SDK pieces they read (@rainbow-me/sdk dist/index.js:42-67,6933-6954).
import SwiftUI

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
  private static let rainbow = "DELEGATION_STATUS_RAINBOW_DELEGATED"
  private static let thirdParty = "DELEGATION_STATUS_THIRD_PARTY_DELEGATED"

  static func isRainbowDelegated(_ status: String?) -> Bool { status == rainbow }
  static func isThirdPartyDelegated(_ status: String?) -> Bool { status == thirdParty }
  static func hasActiveDelegation(_ status: String?) -> Bool { isRainbowDelegated(status) || isThirdPartyDelegated(status) }
  /// getDelegationContractAddress: `revokeAddress ?? currentContract`.
  static func contractAddress(_ delegation: WalletDelegation?) -> String? { delegation?.revokeAddress ?? delegation?.currentContract }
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
  /// utils/featureFlags.ts:12-24 (`isDelegationEnabled` / `useIsDelegationEnabled`): local experimental flag OR remote
  /// `delegation_enabled`. Read `remoteConfig` from the `@Environment(RemoteConfigStore.self)` so views observe it.
  static func isEnabled(remoteConfig: RemoteConfigStore) -> Bool {
    DelegationStatusClient.enabled(remoteConfig: remoteConfig)
  }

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
    let key = Key(address: account?.address ?? "", enabled: DelegationGates.isEnabled(remoteConfig: remoteConfig),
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
