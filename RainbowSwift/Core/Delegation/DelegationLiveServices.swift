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
  private static func quote(_ suggestions: GasSuggestions, chainId: Int, nativePrice: Double?) -> DelegationGasQuote {
    let maxFee = suggestions.maxFeePerGas(.normal)
    let wei = Decimal(1_000_000_000) * Decimal(1_000_000_000)
    let native = nativePrice.map { NSDecimalNumber(decimal: maxFee * Decimal(GasPolicy.defaultGasLimit(chainID: chainId)) / wei).doubleValue * $0 }
    let eip1559: (Decimal, Decimal)? = suggestions.isEIP1559 ? (maxFee, suggestions.priority(for: .normal)) : nil
    return DelegationGasQuote(estimatedFeeNative: native, eip1559: eip1559)
  }

  func quotes(chainId: Int) -> AsyncStream<DelegationGasQuote> {
    AsyncStream { continuation in
      let task = Task {
        var nativePrice: Double?
        while !Task.isCancelled {
          // RN features/gas/redux/gas.ts:459-468 ignores polling failures.
          if let suggestions = try? await GasSuggestions.fetch(chainID: chainId) {
            if nativePrice == nil { nativePrice = await GasNativePrice.fetch(chainID: chainId) }
            continuation.yield(Self.quote(suggestions, chainId: chainId, nativePrice: nativePrice))
          }
          // RN features/gas/redux/gas.ts:459-472.
          do { try await Task.sleep(for: GasPolicy.pollingInterval(chainID: chainId)) } catch { break }
        }
        continuation.finish()
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }
}
