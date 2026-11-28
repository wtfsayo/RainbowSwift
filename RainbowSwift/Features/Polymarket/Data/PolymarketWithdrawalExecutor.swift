// Port of src/features/polymarket/withdrawalConfig.ts
// the executors in src/features/polymarket/withdrawalConfig.ts (executePolymarketWithdrawal,
// executeSameChainWithdrawal, executeQuotedWithdrawal) and collateral.ts buildEnsureUsdcBalanceTransactions.
// The Polymarket wallet (Safe or deposit wallet) executes the batch through the relayer; the user pays no gas.
import Foundation

enum PolymarketWithdrawalExecutor {
  /// A batch the relayer accepted; `confirm()` is RN's `waitForConfirmation`.
  struct Submission: Sendable {
    let response: PolymarketRelayer.Response
    let description: String

    /// waitForRelayerTransaction: wait for the relayer transaction to settle and confirm on Polygon; the confirmed block is
    /// recorded so the following balance read is pinned at or after it (confirmation.ts `latestConfirmedPolygonBlockNumber`).
    func confirm() async throws {
      _ = try await PolymarketRelayer.waitForTransaction(response, description: description)
    }
  }

  /// executePolymarketWithdrawal: a quote (swap or bridge) when one was required, otherwise a plain USDC.e transfer.
  static func execute(
    amount: String, recipient: String, wallet: PolymarketWalletDescriptor, selectedChainID: Int?,
    quote: PolymarketWithdrawalQuote?, signer: PolymarketSigner
  ) async throws -> Submission {
    let isCrossChainSelection = selectedChainID.map { $0 != PolymarketWithdrawalConfig.polygonChainID } ?? false
    if isCrossChainSelection && quote == nil { throw PolymarketWithdrawalError.missingQuote }

    if let quote { return try await executeQuoted(quote, wallet: wallet, signer: signer) }
    return try await executeSameChain(amount: amount, recipient: recipient, wallet: wallet, signer: signer)
  }

  // MARK: Same-chain

  /// executeSameChainWithdrawal: top up USDC.e from pUSD when needed, then transfer it to the recipient.
  private static func executeSameChain(
    amount: String, recipient: String, wallet: PolymarketWalletDescriptor, signer: PolymarketSigner
  ) async throws -> Submission {
    guard AddressValidation.looksLikeAddress(recipient) else { throw PolymarketWithdrawalError.noWallet }
    let rawAmount = try PolymarketNumber.parseUnits(amount, decimals: PolymarketWithdrawalConfig.usdcDecimals)
    guard let raw = PolymarketNumber.decimal(rawAmount), raw > 0 else { throw PolymarketWithdrawalError.invalidAmount }

    var calls = try await ensureUsdcBalance(amount: raw, proxyAddress: wallet.address)
    calls.append(PolymarketCall(
      to: PolymarketWithdrawalConfig.usdcAddress,
      data: PolymarketCodec.calldata(
        "transfer(address,uint256)", [try PolymarketCodec.word(address: recipient), try PolymarketCodec.word(decimal: rawAmount)])))
    let description = PolymarketWithdrawalConfig.sameChainDescription
    let response = try await PolymarketRelayer.submit(wallet: wallet, calls: calls, description: description, signer: signer)
    return Submission(response: response, description: description)
  }

  // MARK: Quoted

  /// executeQuotedWithdrawal: ensure USDC.e for the quoted sell amount, approve the allowance target, then send the quote call.
  private static func executeQuoted(
    _ withdrawal: PolymarketWithdrawalQuote, wallet: PolymarketWalletDescriptor, signer: PolymarketSigner
  ) async throws -> Submission {
    let quote = withdrawal.quote
    guard let target = quote.to, let data = quote.data else { throw PolymarketWithdrawalError.invalidQuote }
    // getPolymarketWallet(getAddress(quote.from)): the quote must be for this trading wallet.
    guard quote.from.lowercased() == wallet.address.lowercased() else {
      throw PolymarketError.failure("[Polymarket] Trading wallet does not match the requested account")
    }
    let value = quote.value ?? "0"
    guard AddressValidation.looksLikeAddress(target), let sellAmount = PolymarketNumber.decimal(quote.sellAmount), sellAmount > 0,
          !value.isEmpty, value.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
      throw PolymarketWithdrawalError.invalidQuote
    }

    var calls = try await ensureUsdcBalance(amount: sellAmount, proxyAddress: wallet.address)
    if quote.allowanceNeeded == true, let spender = quote.allowanceTarget {
      guard AddressValidation.looksLikeAddress(spender) else { throw PolymarketWithdrawalError.invalidQuote }
      calls.append(PolymarketCall(
        to: PolymarketWithdrawalConfig.usdcAddress, data: try PolymarketCodec.erc20ApproveCalldata(spender: spender)))
    }
    calls.append(PolymarketCall(to: target, data: data.hasPrefix("0x") ? data : "0x" + data, value: value))

    let description = PolymarketWithdrawalConfig.quotedDescription
    let response = try await PolymarketRelayer.submit(wallet: wallet, calls: calls, description: description, signer: signer)
    return Submission(response: response, description: description)
  }

  // MARK: Collateral

  /// collateral.ts buildEnsureUsdcBalanceTransactions: unwrap the shortfall of USDC.e from pUSD into the proxy wallet.
  private static func ensureUsdcBalance(amount: Decimal, proxyAddress: String) async throws -> [PolymarketCall] {
    let balance = try await PolymarketChain.erc20Balance(token: PolymarketWithdrawalConfig.usdcAddress, owner: proxyAddress)
    if balance >= amount { return [] }
    return try await PolymarketTrading.unwrapPusdToUsdcCalls(amount: amount - balance, proxyAddress: proxyAddress, recipient: proxyAddress)
  }
}
