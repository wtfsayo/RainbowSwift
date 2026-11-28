// Port of src/features/delegation/hooks/useShouldRevokeDelegation.ts
// Live bindings for the delegation UI boundaries.
//  - DelegationExecutionRevokeService → DelegationExecutionService.revoke (Services/Delegation/DelegationExecutionService.swift),
//    which signs the zero-address authorization, uses the pending nonce and applies the 96_000 intrinsic-gas fallback.
//  - DelegationMeteorologyGasSource → `useGas().startPollingGasFees(chainId)` for the selected (normal) speed:
//    meteorology fee suggestions (features/gas/redux/gas.ts:296-452), default gas limit (gas.ts:49-60, gasUnits.ts:26-29) and the
//    chain's native price. Polling intervals: backendNetworksStore.ts:424-434.
import Foundation

struct DelegationExecutionRevokeService: DelegationRevokeService {
  let service: DelegationExecutionService
  let wallet: WalletService

  @MainActor
  func revoke(account: Account, chainId: Int, maxFeePerGas: String, maxPriorityFeePerGas: String) async throws -> String {
    try await service.revoke(account: account, chainId: chainId, maxFeePerGas: maxFeePerGas,
                             maxPriorityFeePerGas: maxPriorityFeePerGas, wallet: wallet)
  }
}

struct DelegationMeteorologyGasSource: DelegationGasSource {
  /// getDefaultGasLimit: arbitrum_basic_tx 735000, otherwise ethUnits.basic_tx 21000 (the revoke panel never sets a gas limit).
  private static func defaultGasLimit(chainId: Int) -> Decimal { chainId == 42161 ? 735_000 : 21_000 }

  /// getDefaultPollingInterval.
  private static func pollingInterval(chainId: Int) -> Duration {
    switch chainId {
    case 137: return .milliseconds(2_000)
    case 42161, 56: return .milliseconds(3_000)
    default: return .milliseconds(5_000)
    }
  }

  private static func quote(_ suggestions: PolymarketDepositGasSuggestions, chainId: Int, nativePrice: Double?) -> DelegationGasQuote {
    let maxFee = suggestions.maxFeePerGas(.normal)
    let wei = Decimal(1_000_000_000) * Decimal(1_000_000_000)
    let native = nativePrice.map { NSDecimalNumber(decimal: maxFee * defaultGasLimit(chainId: chainId) / wei).doubleValue * $0 }
    switch suggestions.model {
    case .eip1559(_, let priority):
      return DelegationGasQuote(estimatedFeeNative: native, eip1559: (maxFee, priority[.normal] ?? 0))
    case .legacy:
      // getRevokeTransactionGasOptions returns null for legacy fee params: the fee shows, but revoking cannot start.
      return DelegationGasQuote(estimatedFeeNative: native, eip1559: nil)
    }
  }

  func quotes(chainId: Int) -> AsyncStream<DelegationGasQuote> {
    AsyncStream { continuation in
      let task = Task {
        var nativePrice: Double?
        while !Task.isCancelled {
          if let suggestions = try? await PolymarketDepositGasSuggestions.fetch(chainID: chainId) {
            if nativePrice == nil { nativePrice = await PolymarketDepositNativePrice.fetch(chainID: chainId) }
            continuation.yield(Self.quote(suggestions, chainId: chainId, nativePrice: nativePrice))
          }
          do { try await Task.sleep(for: Self.pollingInterval(chainId: chainId)) } catch { break }
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
