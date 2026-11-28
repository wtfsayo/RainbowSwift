// Port of src/__swaps__/screens/Swap/Swap.tsx
import Foundation
import Observation

@MainActor @Observable final class SwapWorkflow {
  var quote: SwapQuote?
  var quoteRequestID = ""
  var quoteFetchID: UUID?
  var error: String?
  var quoteErrorCode: Int?
  var executing = false
  var transactionHash: String?
  var quoteUpdatedAt: Date?

  func poll(_ request: SwapQuoteRequest, inputsID: String, isCurrent: () -> Bool, canAccept: () -> Bool) async throws {
    while !Task.isCancelled {
      let fetchID = UUID()
      quoteFetchID = fetchID
      do {
        defer { if quoteFetchID == fetchID { quoteFetchID = nil } }
        do {
          let result = try await SwapQuoteClient().quote(request)
          try Task.checkCancellation()
          guard isCurrent(), canAccept() else { return }
          guard result.chainId == request.chainId, result.from.lowercased() == request.fromAddress.lowercased(),
                result.sellTokenAddress.lowercased() == request.sellTokenAddress.lowercased(),
                result.buyTokenAddress.lowercased() == request.buyTokenAddress.lowercased(),
                (request.sellAmount.map { result.sellAmount == $0 } ?? (result.buyAmount == request.buyAmount)) else {
            throw SwapExecutionError.invalidQuote
          }
          if request.chainId != request.toChainId {
            guard result.swapType == "cross-chain", result.targets(request.fromAddress) else { throw SwapExecutionError.invalidQuote }
          }
          quote = result
          quoteRequestID = inputsID
          quoteUpdatedAt = Date()
          error = nil
          quoteErrorCode = nil
        } catch is CancellationError {
          return
        } catch {
          guard !Task.isCancelled, isCurrent() else { return }
          quote = nil
          quoteErrorCode = (error as? SwapQuoteClient.QuoteFailure).map { $0.error_code ?? 501 }
          self.error = error.localizedDescription
        }
      }
      // RN __swaps__/screens/Swap/hooks/useSwapInputsController.ts:525-529.
      try await Task.sleep(for: .seconds(SwapRefreshPolicy.interval))
    }
  }
}
