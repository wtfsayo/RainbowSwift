// Port of src/features/delegation/components/SmartWalletActivationCallout.tsx
// Box (centered, caller style) → Text center, labelQuinary, 11pt heavy: wallet.delegations.will_delegate_callout (:53-59).
// Renders nothing unless execution will delegate: useWillExecuteDelegation (willDelegate.ts:227-236) =
//   delegation flag (featureFlags.ts) ∧ wallet exists and is not hardware/read-only (willDelegate.ts:238-240) ∧ the SDK's
//   `useWillDelegate(address, chainId)` (refreshed every 15 s, SDK dist/index.js:11495-11500,11539-11550).
import SwiftUI

struct SmartWalletActivationCallout: View {
  /// `getWalletWithAccount(address)`: the wallet that owns the address; nil hides the callout.
  let wallet: Account?
  let chainId: Int
  /// `useWillDelegate`: `DelegationExecutionService(remoteConfig:).willDelegate(account:chainId:)`.
  let willDelegate: (Account, Int) async -> Bool?

  @Environment(RemoteConfigStore.self) private var remoteConfig
  @State private var sdkWillDelegate: Bool?

  private static let refreshInterval: Duration = .seconds(15)

  private struct Key: Hashable {
    let account: Account?
    let chainId: Int
    let enabled: Bool
  }

  var body: some View {
    let enabled = DelegationStatusClient.enabled(remoteConfig: remoteConfig)
    let visible = DelegationGates.willExecuteDelegation(delegationEnabled: enabled, wallet: wallet, sdkWillDelegate: sdkWillDelegate ?? false)
    Group {
      if visible {
        RText(L.t("wallet.delegations.will_delegate_callout"), .mini11, weight: .heavy, token: .labelQuinary, align: .center)
          .frame(maxWidth: .infinity)
          .accessibilityIdentifier("smart-wallet-activation-callout")
      }
    }
    .task(id: Key(account: wallet, chainId: chainId, enabled: enabled && DelegationGates.canUseDelegatedWallet(wallet))) { @MainActor in
      guard let wallet, enabled, DelegationGates.canUseDelegatedWallet(wallet) else {
        sdkWillDelegate = false
        return
      }
      // useFreshDelegationStatus: refresh on mount and every 15 s while mounted.
      while !Task.isCancelled {
        let result = await willDelegate(wallet, chainId)
        if Task.isCancelled { return }
        sdkWillDelegate = result
        do { try await Task.sleep(for: Self.refreshInterval) } catch { return }
      }
    }
  }
}
