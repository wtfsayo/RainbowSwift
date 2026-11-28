// Port of src/systems/funding/stores/createWithdrawalQuoteStore.ts
// the withdrawal quote path of src/systems/funding: stores/createWithdrawalQuoteStore.ts (createQuoteFetcher),
// utils/sameChainQuote.ts, utils/crosschainQuote.ts, and the quote guards of src/__swaps__/utils/quotes.ts.
import Foundation

/// The validated quote behind a quoted withdrawal (WithdrawalSwapQuote): the Polymarket wallet sells USDC.e and the buy token
/// is delivered to `destReceiver` (the signed-in account).
struct PolymarketWithdrawalQuote {
  let quote: SwapQuote
  let route: PolymarketWithdrawalRoute
  let targetChainID: Int

  /// Raw buy-token amount quoted to arrive.
  var buyAmount: String { quote.buyAmount }
}

struct PolymarketWithdrawalQuoteClient {
  var baseURL = Env.swapBaseURL

  /// createQuoteFetcher. nil mirrors RN `null` (no quote required, no amount, or no quote); thrown errors mirror
  /// `throw new Error(result.message)` and validation failures.
  func quote(proxy: String, recipient: String, buyToken: String, targetChainID: Int, amount: String) async throws -> PolymarketWithdrawalQuote? {
    let route = PolymarketWithdrawalRoute.requirement(buyToken: buyToken, targetChainID: targetChainID)
    guard route.requiresQuote else { return nil }

    let raw = try PolymarketNumber.parseUnits(amount, decimals: PolymarketWithdrawalConfig.usdcDecimals)
    guard raw != "0" else { return nil }
    let crosschain = route == .crossChain

    let request = SwapQuoteRequest(
      chainId: PolymarketWithdrawalConfig.polygonChainID, toChainId: targetChainID, fromAddress: proxy,
      sellTokenAddress: PolymarketWithdrawalConfig.usdcAddress, buyTokenAddress: buyToken,
      sellAmount: raw, buyAmount: nil, slippage: PolymarketWithdrawalConfig.quoteSlippage,
      currency: NativeCurrency.selected.code, destReceiver: recipient,
      feePercentageBasisPoints: PolymarketWithdrawalConfig.feeBasisPoints, refuel: crosschain)
    let (data, _) = try await URLSession.shared.data(from: try request.url(baseURL: baseURL))
    try Task.checkCancellation()

    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    if object["error"] as? Bool == true {
      let message = object["message"] as? String ?? PolymarketWithdrawalError.noValidQuote.localizedDescription
      // shouldSuppressQuoteError
      if message == "error parsing sellAmount" { return nil }
      throw PolymarketWithdrawalError.quote(message)
    }
    guard object["sellAmount"] != nil, object["buyAmount"] != nil else { return nil }
    let quote = try JSONDecoder().decode(SwapQuote.self, from: data)

    // The wallet signs `quote.to` / `quote.data`: it must be the quote that was asked for.
    guard quote.chainId == PolymarketWithdrawalConfig.polygonChainID,
          quote.from.lowercased() == proxy.lowercased(),
          quote.sellTokenAddress.lowercased() == PolymarketWithdrawalConfig.usdcAddress.lowercased(),
          quote.buyTokenAddress.lowercased() == buyToken.lowercased(),
          quote.sellAmount == raw,
          let target = quote.to, AddressValidation.looksLikeAddress(target),
          target.lowercased() != "0x0000000000000000000000000000000000000000",
          quote.data != nil else { throw PolymarketWithdrawalError.invalidQuote }

    if crosschain {
      // isCrosschainQuote: swapType must be cross-chain.
      guard quote.swapType == "cross-chain" else { return nil }
      // fetchAndValidateCrosschainQuote: every route must target the recipient.
      guard try JSONDecoder().decode(PolymarketDepositRoutes.self, from: data).targets(recipient) else {
        throw PolymarketWithdrawalError.crosschainRecipient
      }
    } else {
      // sameChainQuote.ts: `{ ...result, swapType: SwapType.normal }`; wrap/unwrap can never sell USDC.e for another token.
      guard quote.swapType != "wrap", quote.swapType != "unwrap" else { throw PolymarketWithdrawalError.invalidQuote }
    }
    return PolymarketWithdrawalQuote(quote: quote, route: route, targetChainID: targetChainID)
  }
}
