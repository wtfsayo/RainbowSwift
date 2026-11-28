// Port of src/features/polymarket/utils/polymarketOrderExecution.ts
import Foundation

// MARK: - Public models

struct PolymarketOrderAmounts: Equatable, Sendable {
  var tokens: Decimal
  var usd: Decimal
}

/// RN `OrderQuote` (polymarketOrderReconciliation.ts), assembled by PolymarketNewPositionSheet from the buy execution quote.
struct PolymarketOrderQuote: Sendable {
  /// `amountToWin`: shares the quote expects to receive.
  var expectedTokens: Decimal
  /// `amountToWin * averagePrice`.
  var expectedUsd: Decimal
  /// `fee`: quotedTotalFeeUsd (platform fee + Rainbow fee).
  var quotedTotalFeeUsd: Decimal
  /// `rainbowFee`: quotedRainbowFeeUsd.
  var quotedRainbowFeeUsd: Decimal
  /// `bestPrice`.
  var bestPriceUsd: Decimal
  /// `worstPrice`: the quoted order price limit.
  var orderPriceUsd: Decimal
  var spread: Decimal
}

/// Inputs of `executePolymarketBuyPosition` (polymarketOrderExecution.ts).
struct PolymarketBuyOrder: Sendable {
  /// `market.clobTokenIds[outcomeIndex]` (V1 token ID or V2 position ID).
  let tokenID: String
  /// `market.conditionId`.
  let conditionID: String
  /// `market.version`.
  let version: PolymarketMarketVersion
  /// `market.negRisk`.
  let negRisk: Bool
  /// `market.secondsDelay`.
  let secondsDelay: Int
  /// `market.orderPriceMinTickSize`.
  let minTickSize: Double
  /// The order book's `tick_size`, preferred over `minTickSize` for delayed markets.
  let bookTickSize: Double?
  /// `orderSpendCap` from the buy execution quote.
  let orderSpendCapUsd: Decimal
  /// The wallet's collateral balance as shown to the user (usePolymarketBalanceStore.getBalance).
  let availableBalanceUsd: Decimal
  let quote: PolymarketOrderQuote
}

/// How the accepted order ended up (the RN `followUp` promise, minus the store updates, which stay with the caller).
enum PolymarketOrderSettlement: Sendable {
  /// Settled on-chain. `feeCollectedUsd` is nil when the Rainbow fee transfer is still uncertain (the fee stays reserved).
  case matched(amounts: PolymarketOrderAmounts, feeCollectedUsd: Decimal?)
  /// The order or its trades failed/canceled: discard optimistic updates.
  case failed
  /// Settlement could not be confirmed in time: refetch positions and balance.
  case unresolved
  /// A delayed order never confirmed.
  case unconfirmed(String)
}

struct PolymarketOrderSubmission: Sendable {
  /// `status` is "matched" (filled), or "delayed" (accepted, fill unconfirmed: RN presents the "unconfirmed" alert).
  let response: PolymarketOrderResponse
  let wallet: PolymarketWalletDescriptor
  /// Continues observation, settlement and Rainbow fee collection. Never throws.
  let settlement: Task<PolymarketOrderSettlement, Never>
  var pendingFill: Task<PolymarketOrderFill, Error>? = nil

  var isDelayed: Bool { response.status?.lowercased() == "delayed" }
}

// MARK: - Execution

enum PolymarketTrading {
  /// polymarketOrderExecution.ts `executePolymarketBuyPosition`.
  ///
  /// Authenticates the user once, resolves the wallet, makes sure approvals and pUSD collateral are in place (through the
  /// relayer), signs the market order and posts it to the CLOB. Throws `PolymarketError.buyPosition` for approval/collateral
  /// failures and `PolymarketError.failure(<CLOB text>)` for rejected orders (`isUnfilledOrder` for FOK misses).
  static func buy(_ order: PolymarketBuyOrder, signer: PolymarketSigner? = nil) async throws -> PolymarketOrderSubmission {
    let signer = try await resolve(signer)
    let wallet = try await PolymarketWalletResolver.descriptor(owner: signer.address)
    let client = PolymarketClobClient(wallet: wallet, signer: signer)
    _ = try await client.credentials()

    let price = orderPriceLimit(price: order.quote.orderPriceUsd, side: .buy, order: order)
    let asset: PolymarketOrderAsset = try routing(order)

    do {
      try await ensureTradingApprovals(client: client, wallet: wallet, version: order.version, side: .buy, signer: signer)
    } catch {
      throw PolymarketError.buyPosition(.tradingApprovalFailed, underlying: error.localizedDescription)
    }

    do {
      let usdcBalance = try await PolymarketChain.erc20Balance(token: PolymarketConfig.usdcAddress, owner: wallet.address)
      if usdcBalance > 0 { try await wrapUsdcToPusd(amount: usdcBalance, wallet: wallet, signer: signer) }
    } catch {
      throw PolymarketError.buyPosition(.collateralConversionFailed, underlying: error.localizedDescription)
    }

    try await client.updateBalanceAllowance(assetType: "COLLATERAL")

    let spendCap = PolymarketNumber.double(order.orderSpendCapUsd)
    let quotedNotional = PolymarketNumber.double(order.quote.expectedUsd)
    let userBalance = PolymarketNumber.double(order.availableBalanceUsd)
    let marketOrder = PolymarketMarketOrder(
      side: .buy,
      asset: asset,
      amount: order.secondsDelay > 0 ? min(spendCap, quotedNotional) : spendCap,
      price: price,
      userUSDCBalance: min(userBalance, spendCap)
    )
    let result = try await client.createAndPostMarketOrder(marketOrder, negRisk: order.negRisk)
    let accepted = try await resolveSuccessfulOrderResult(client: client, response: result, order: order)

    let settlement = Task<PolymarketOrderSettlement, Never> {
      await PolymarketOrderReconciler.reconcile(accepted: accepted, order: order, client: client, wallet: wallet, signer: signer)
    }
    return PolymarketOrderSubmission(response: accepted.response, wallet: wallet, settlement: settlement, pendingFill: accepted.pendingFill)
  }

  private static func resolve(_ signer: PolymarketSigner?) async throws -> PolymarketSigner {
    if let signer { return signer }
    return try await PolymarketSigner.authenticated()
  }

  /// getOrderRouting: V1 markets trade by token ID, V2 markets by position ID.
  private static func routing(_ order: PolymarketBuyOrder) throws -> PolymarketOrderAsset {
    guard !order.tokenID.isEmpty, order.tokenID.allSatisfy({ $0.isASCII && $0.isNumber }) else {
      throw PolymarketError.failure("[polymarket] Invalid trading asset ID")
    }
    switch order.version {
    case .v1: return .tokenID(order.tokenID)
    case .v2: return .positionID(order.tokenID)
    }
  }

  /// getOrderPriceLimit: delayed markets widen the limit by $0.01, clamped to the tick bounds.
  private static func orderPriceLimit(price: Decimal, side: PolymarketSide, order: PolymarketBuyOrder) -> Double {
    if order.secondsDelay <= 0 { return PolymarketNumber.double(price) }
    let tick = order.bookTickSize ?? order.minTickSize
    let slippage = Decimal(string: PolymarketConfig.delayedOrderSlippageUsd) ?? 0
    switch side {
    case .buy: return min(1 - tick, PolymarketNumber.double(price + slippage))
    case .sell: return max(tick, PolymarketNumber.double(price - slippage))
    }
  }

  // MARK: Approvals

  /// tradingApprovals.ts ensureTradingApprovals.
  static func ensureTradingApprovals(
    client: PolymarketClobClient, wallet: PolymarketWalletDescriptor, version: PolymarketMarketVersion, side: PolymarketSide,
    signer: PolymarketSigner
  ) async throws {
    let calls = try await tradingApprovalCalls(owner: wallet.address, version: version, side: side)
    if calls.isEmpty { return }

    Log.debug("[polymarket] Setting \(calls.count) approval(s)")
    try await PolymarketRelayer.execute(wallet: wallet, calls: calls, description: "trading approvals", signer: signer)
    Log.debug("[polymarket] Approvals set successfully")

    if version == .v1, side == .sell {
      await PolymarketClob.syncCollateralBalance(wallet: wallet, signer: signer)
    }
  }

  private static func tradingApprovalCalls(owner: String, version: PolymarketMarketVersion, side: PolymarketSide) async throws -> [PolymarketCall] {
    if version == .v2 {
      if side == .buy { return try await missingPusdApproval(owner: owner, spender: PolymarketConfig.exchangeV3) }
      return try await missingOperatorApproval(
        owner: owner, token: PolymarketConfig.positionManager, operatorAddress: PolymarketConfig.exchangeV3
      )
    }

    let operators = [PolymarketConfig.ctfExchange, PolymarketConfig.negRiskCtfExchange, PolymarketConfig.negRiskAdapter]
    var calls: [PolymarketCall] = []
    for spender in operators { calls += try await missingPusdApproval(owner: owner, spender: spender) }
    for spender in operators {
      calls += try await missingOperatorApproval(owner: owner, token: PolymarketConfig.ctf, operatorAddress: spender)
    }
    return calls
  }

  /// erc20Approval.ts getMissingErc20ApprovalTransaction: approve(spender, maxUint256) when the allowance is short.
  static func missingErc20Approval(token: String, owner: String, spender: String, amount: Data) async throws -> [PolymarketCall] {
    if try await PolymarketChain.hasSufficientErc20Allowance(token: token, owner: owner, spender: spender, amount: amount) { return [] }
    return [PolymarketCall(to: token, data: try PolymarketCodec.erc20ApproveCalldata(spender: spender))]
  }

  private static func missingPusdApproval(owner: String, spender: String) async throws -> [PolymarketCall] {
    try await missingErc20Approval(token: PolymarketConfig.pusdAddress, owner: owner, spender: spender, amount: PolymarketCodec.maxUint256)
  }

  private static func missingOperatorApproval(owner: String, token: String, operatorAddress: String) async throws -> [PolymarketCall] {
    if try await PolymarketChain.isApprovedForAll(token: token, owner: owner, operatorAddress: operatorAddress) { return [] }
    return [PolymarketCall(to: token, data: try PolymarketCodec.setApprovalForAllCalldata(operatorAddress: operatorAddress))]
  }

  // MARK: Collateral

  /// collateral.ts wrapUsdcToPusd: approve USDC.e for the onramp when needed, then wrap into the proxy wallet.
  static func wrapUsdcToPusd(amount: Decimal, wallet: PolymarketWalletDescriptor, signer: PolymarketSigner) async throws {
    let units = PolymarketNumber.string(amount)
    var calls = try await missingErc20Approval(
      token: PolymarketConfig.usdcAddress, owner: wallet.address, spender: PolymarketConfig.collateralOnramp,
      amount: try PolymarketCodec.word(decimal: units)
    )
    calls.append(PolymarketCall(
      to: PolymarketConfig.collateralOnramp,
      data: try PolymarketCodec.wrapCalldata(asset: PolymarketConfig.usdcAddress, to: wallet.address, amount: units)
    ))
    try await PolymarketRelayer.execute(wallet: wallet, calls: calls, description: "wrap USDC.e to pUSD", signer: signer)
  }

  /// collateral.ts buildUnwrapPusdToUsdcTransactions.
  static func unwrapPusdToUsdcCalls(amount: Decimal, proxyAddress: String, recipient: String) async throws -> [PolymarketCall] {
    let units = PolymarketNumber.string(amount)
    var calls = try await missingErc20Approval(
      token: PolymarketConfig.pusdAddress, owner: proxyAddress, spender: PolymarketConfig.collateralOfframp,
      amount: try PolymarketCodec.word(decimal: units)
    )
    calls.append(PolymarketCall(
      to: PolymarketConfig.collateralOfframp,
      data: try PolymarketCodec.unwrapCalldata(asset: PolymarketConfig.usdcAddress, to: recipient, amount: units)
    ))
    return calls
  }

  // MARK: Accepted order

  /// polymarketOrderExecution.ts resolveSuccessfulOrderResult.
  private static func resolveSuccessfulOrderResult(
    client: PolymarketClobClient, response: PolymarketOrderResponse, order: PolymarketBuyOrder
  ) async throws -> PolymarketAcceptedOrder {
    if !response.success || !response.errorMsg.isEmpty {
      throw PolymarketError.failure(response.errorMsg.isEmpty ? "Order was not successful" : response.errorMsg)
    }
    if response.status?.lowercased() != "delayed" { return PolymarketAcceptedOrder(response: response, pendingFill: nil) }

    let pendingFill = Task {
      try await PolymarketOrderReconciler.waitForDelayedOrder(
        client: client, orderID: response.orderID, market: order.conditionID, secondsDelay: order.secondsDelay
      )
    }
    let fill = try await PolymarketOrderReconciler.visibleFill(pendingFill, secondsDelay: order.secondsDelay)

    var updated = response
    updated.status = fill == nil ? "delayed" : "matched"
    return PolymarketAcceptedOrder(response: updated, pendingFill: pendingFill)
  }
}

/// One-shot gate so a continuation is resumed by whichever of two racing tasks finishes first.
final class PolymarketResumeGate: @unchecked Sendable {
  private let lock = NSLock()
  private var claimed = false

  func claim() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if claimed { return false }
    claimed = true
    return true
  }
}

extension PolymarketOrderReconciler {
  static func visibleFill(_ pendingFill: Task<PolymarketOrderFill, Error>, secondsDelay: Int) async throws -> PolymarketOrderFill? {
    try await withCheckedThrowingContinuation { continuation in
      let gate = PolymarketResumeGate()
      Task {
        do {
          let value = try await pendingFill.value
          if gate.claim() { continuation.resume(returning: value) }
        } catch {
          if gate.claim() { continuation.resume(throwing: error) }
        }
      }
      Task {
        // RN polymarketOrderExecution.ts:219 races the fill against the visibility deadline.
        do {
          try await Task.sleep(for: .seconds(Double(secondsDelay) + PolymarketConfig.fillVisibilityGrace))
          if gate.claim() { continuation.resume(returning: nil) }
        } catch {
          if gate.claim() { continuation.resume(throwing: error) }
        }
      }
    }
  }
}

// MARK: - Reconciliation

struct PolymarketOrderFill: Sendable {
  var amounts: PolymarketOrderAmounts
  var tradeIDs: [String]
  var transactionHashes: [String]?
}

/// RN `AcceptedOrder`.
struct PolymarketAcceptedOrder: Sendable {
  let response: PolymarketOrderResponse
  let pendingFill: Task<PolymarketOrderFill, Error>?
}

/// Port of polymarketOrderReconciliation.ts (order matching + settlement) and collectPolymarketTradeFee.ts, for buys.
enum PolymarketOrderReconciler {
  private static let pollInterval: Duration = .seconds(1)
  private static let pollTimeout: TimeInterval = 120
  private static let terminalFailureStatuses: Set<String> = [
    "canceled", "canceled_market_resolved", "expired", "failed", "invalid", "rejected",
  ]

  private enum Match {
    case matched(PolymarketOrderAmounts)
    case failed
    case unresolved
  }

  private enum TradeSettlement {
    case pending
    case failed
    case resolved([String])
  }

  /// reconcileAcceptedPolymarketOrder (buy), without the optimistic position/balance bookkeeping.
  static func reconcile(
    accepted: PolymarketAcceptedOrder, order: PolymarketBuyOrder, client: PolymarketClobClient, wallet: PolymarketWalletDescriptor,
    signer: PolymarketSigner
  ) async -> PolymarketOrderSettlement {
    var fill: PolymarketOrderFill?
    if let pending = accepted.pendingFill {
      do {
        fill = try await pending.value
      } catch {
        Log.error("[polymarket] Could not confirm delayed order: \(error.localizedDescription)")
        return .unconfirmed(error.localizedDescription)
      }
    }

    let acceptedAmounts = fill?.amounts ?? matchedAmounts(from: accepted.response)
    let match = await resolveOrderMatch(client: client, response: accepted.response, acceptedAmounts: acceptedAmounts, fill: fill)

    switch match {
    case .failed: return .failed
    case .unresolved: return .unresolved
    case .matched(let amounts):
      let collected = await collectTradeFee(
        matched: amounts, orderID: accepted.response.orderID, quotedFeeUsd: order.quote.quotedRainbowFeeUsd, wallet: wallet, signer: signer
      )
      return .matched(amounts: amounts, feeCollectedUsd: collected)
    }
  }

  static func reconcileSell(
    accepted: PolymarketAcceptedOrder, quote: PolymarketOrderQuote, client: PolymarketClobClient,
    wallet: PolymarketWalletDescriptor, signer: PolymarketSigner
  ) async -> PolymarketOrderSettlement {
    var fill: PolymarketOrderFill?
    if let pending = accepted.pendingFill {
      do {
        fill = try await pending.value
      } catch {
        Log.error("[polymarket] Could not confirm delayed order: \(error.localizedDescription)")
        return .unconfirmed(error.localizedDescription)
      }
    }

    var acceptedAmounts: PolymarketOrderAmounts?
    if accepted.response.status?.lowercased() == "matched",
       let tokens = PolymarketNumber.decimal(accepted.response.makingAmount),
       let usd = PolymarketNumber.decimal(accepted.response.takingAmount) {
      let amounts = PolymarketOrderAmounts(tokens: tokens, usd: usd)
      if areUsable(amounts) { acceptedAmounts = amounts }
    }
    let match = await resolveOrderMatch(client: client, response: accepted.response, acceptedAmounts: fill?.amounts ?? acceptedAmounts, fill: fill)
    switch match {
    case .failed: return .failed
    case .unresolved: return .unresolved
    case .matched(let amounts):
      let collected = await collectTradeFee(
        matched: amounts, orderID: accepted.response.orderID, quotedFeeUsd: quote.quotedRainbowFeeUsd, wallet: wallet, signer: signer
      )
      return .matched(amounts: amounts, feeCollectedUsd: collected)
    }
  }

  // MARK: Amounts

  private static func areUsable(_ amounts: PolymarketOrderAmounts) -> Bool { amounts.tokens > 0 && amounts.usd > 0 }

  /// getMatchedAmountsFromAcceptedOrder (buy): tokens = takingAmount, usd = makingAmount.
  private static func matchedAmounts(from response: PolymarketOrderResponse) -> PolymarketOrderAmounts? {
    guard response.status?.lowercased() == "matched",
          let tokens = PolymarketNumber.decimal(response.takingAmount), let usd = PolymarketNumber.decimal(response.makingAmount) else { return nil }
    let amounts = PolymarketOrderAmounts(tokens: tokens, usd: usd)
    return areUsable(amounts) ? amounts : nil
  }

  /// getMatchedAmountsFromPolledOrder.
  private static func polledAmounts(from order: PolymarketOpenOrder) -> PolymarketOrderAmounts? {
    guard let tokens = PolymarketNumber.decimal(order.sizeMatched), let price = PolymarketNumber.decimal(order.price) else { return nil }
    let amounts = PolymarketOrderAmounts(tokens: tokens, usd: tokens * price)
    return areUsable(amounts) ? amounts : nil
  }

  // MARK: Delayed orders

  /// waitForDelayedOrder.
  // RN polymarketOrderReconciliation.ts:217-247 waits for the matching delay and polls with backoff.
  static func waitForDelayedOrder(client: PolymarketClobClient, orderID: String, market: String, secondsDelay: Int) async throws -> PolymarketOrderFill {
    if secondsDelay > 0 { try await Task.sleep(for: .seconds(secondsDelay)) }

    let deadline = Date().addingTimeInterval(pollTimeout)
    var interval: TimeInterval = 0.25

    while Date() < deadline {
      let order = try? await client.getOrder(orderID)
      let status = order?.status?.lowercased()
      if let status, terminalFailureStatuses.contains(status) {
        throw PolymarketError.failure("Polymarket order \(orderID) was \(status)")
      }
      if Date() >= deadline { break }

      if status == nil || status == "matched" {
        if let trades = try? await client.getTrades(market: market), let fill = try orderFill(orderID: orderID, trades: trades),
           fill.tradeIDs.count >= (order?.associateTrades.count ?? 0) {
          return fill
        }
      }

      try await Task.sleep(for: .seconds(max(0, min(interval, deadline.timeIntervalSinceNow))))
      interval = min(interval * 2, 4)
    }
    throw PolymarketError.failure("Polymarket order \(orderID) was not confirmed")
  }

  /// getOrderFill.
  private static func orderFill(orderID: String, trades: [PolymarketTrade]) throws -> PolymarketOrderFill? {
    var fill: PolymarketOrderFill?
    for trade in trades where trade.takerOrderID == orderID {
      if trade.status == "FAILED" { throw PolymarketError.failure("Polymarket trade \(trade.id) failed") }

      var current = fill ?? PolymarketOrderFill(amounts: PolymarketOrderAmounts(tokens: 0, usd: 0), tradeIDs: [], transactionHashes: [])
      current.tradeIDs.append(trade.id)
      if let hash = trade.transactionHash, !hash.isEmpty, trade.status != "RETRYING" {
        current.transactionHashes?.append(hash)
      } else {
        current.transactionHashes = nil
      }

      let size = PolymarketNumber.decimal(trade.size) ?? 0
      current.amounts.tokens += size
      if trade.makerOrders.isEmpty {
        current.amounts.usd += size * (PolymarketNumber.decimal(trade.price) ?? 0)
      } else {
        for maker in trade.makerOrders {
          let makerPrice = PolymarketNumber.decimal(maker.price) ?? 0
          let price = maker.assetID == trade.assetID ? makerPrice : 1 - makerPrice
          current.amounts.usd += (PolymarketNumber.decimal(maker.matchedAmount) ?? 0) * price
        }
      }
      fill = current
    }
    return fill
  }

  // MARK: Matching

  /// resolveOrderMatch.
  private static func resolveOrderMatch(
    client: PolymarketClobClient, response: PolymarketOrderResponse, acceptedAmounts: PolymarketOrderAmounts?, fill: PolymarketOrderFill?
  ) async -> Match {
    let orderID = response.orderID
    var status = fill != nil ? "matched" : (response.status?.lowercased() ?? "")

    do {
      let startedAt = Date()
      let tradeIDs = fill?.tradeIDs ?? response.tradeIDs
      let acceptedHashes = fill != nil ? fill?.transactionHashes : response.transactionsHashes

      if let acceptedAmounts, let acceptedHashes, !acceptedHashes.isEmpty, try await confirmOrderSettlement(acceptedHashes) {
        return .matched(acceptedAmounts)
      }

      // RN polymarketOrderReconciliation.ts:299-326 polls settlement.
      while Date().timeIntervalSince(startedAt) < pollTimeout {
        let known = acceptedAmounts != nil && !(tradeIDs ?? []).isEmpty
        var order: PolymarketOpenOrder?
        if !known { order = try await client.getOrder(orderID) }
        let ids = (tradeIDs ?? []).isEmpty ? order?.associateTrades : tradeIDs

        if let polled = order?.status { status = polled.lowercased() }

        if status == "matched", let ids, !ids.isEmpty {
          let amounts = acceptedAmounts ?? order.flatMap(polledAmounts)
          let settlement = try await tradeSettlement(client: client, ids: ids)

          if case .failed = settlement {
            Log.warn("[polymarket] order \(orderID) match failed: trade failed")
            return .failed
          }
          if let amounts, case .resolved(let hashes) = settlement, try await confirmOrderSettlement(hashes) {
            return .matched(amounts)
          }
        }

        if terminalFailureStatuses.contains(status) {
          Log.warn("[polymarket] order \(orderID) match failed: \(status)")
          return .failed
        }
        try await Task.sleep(for: pollInterval)
      }

      Log.warn("[polymarket] order \(orderID) match unresolved: timeout (\(status))")
      return .unresolved
    } catch {
      Log.warn("[polymarket] order \(orderID) match unresolved: \(error.localizedDescription)")
      return .unresolved
    }
  }

  /// getMatchedOrderSettlement.
  private static func tradeSettlement(client: PolymarketClobClient, ids: [String]) async throws -> TradeSettlement {
    var hashes: [String] = []
    for id in ids where !id.isEmpty {
      guard let trade = try await client.getTrades(id: id, onlyFirstPage: true).first(where: { $0.id == id }) else { return .pending }
      let status = trade.status.lowercased()
      if status == "failed" { return .failed }
      if status == "retrying" { return .pending }
      guard let hash = trade.transactionHash, !hash.isEmpty else { return .pending }
      hashes.append(hash)
    }
    return hashes.isEmpty ? .pending : .resolved(hashes)
  }

  /// confirmOrderSettlement: every settlement transaction confirmed on Polygon; a revert is "not settled".
  private static func confirmOrderSettlement(_ hashes: [String]) async throws -> Bool {
    let nonEmpty = hashes.filter { !$0.isEmpty }
    if nonEmpty.isEmpty { return false }
    do {
      for hash in nonEmpty { try await PolymarketChain.awaitConfirmation(hash: hash) }
      return true
    } catch PolymarketError.transactionFailed(_) {
      return false
    }
  }

  // MARK: Rainbow fee

  private static func truncate(_ value: Decimal, scale: Int) -> Decimal {
    var input = value
    var result = Decimal()
    NSDecimalRound(&result, &input, scale, .down)
    return result
  }


  /// collectPolymarketTradeFee.ts: unwraps the fee to USDC.e and sends it to Rainbow's recipient from the proxy wallet.
  /// Returns nil when collection remains uncertain so the fee stays reserved.
  static func collectTradeFee(
    matched: PolymarketOrderAmounts, orderID: String, quotedFeeUsd: Decimal, wallet: PolymarketWalletDescriptor, signer: PolymarketSigner
  ) async -> Decimal? {
    var submissionAttempted = false
    do {
      let feeString = try PolymarketTradeFee.calculateFeeToCollectUsd(
        tokens: AmountFormatting.plainString(matched.tokens),
        usd: AmountFormatting.plainString(matched.usd),
        quotedFeeUsd: AmountFormatting.plainString(quotedFeeUsd)
      )
      guard let feeUsd = Decimal(string: feeString, locale: Locale(identifier: "en_US_POSIX")) else {
        throw PolymarketError.failure("Invalid Polymarket trade fee")
      }
      // getTradeFeeAmount: pUSD base units (6 decimals), truncated.
      let units = truncate(feeUsd * 1_000_000, scale: 0)
      if units <= 0 { return 0 }

      let calls = try await PolymarketTrading.unwrapPusdToUsdcCalls(
        amount: units, proxyAddress: wallet.address, recipient: PolymarketConfig.rainbowFeeRecipient
      )
      submissionAttempted = true
      try await PolymarketRelayer.execute(wallet: wallet, calls: calls, description: "collect Rainbow Polymarket fee", signer: signer)
      return units / 1_000_000
    } catch {
      Log.error("[collectPolymarketTradeFee] Error collecting fee for order \(orderID): \(error.localizedDescription)")
      if submissionAttempted, !isTransactionFailure(error) { return nil }
      return 0
    }
  }

  private static func isTransactionFailure(_ error: Error) -> Bool {
    if case PolymarketError.transactionFailed(_) = error { return true }
    return false
  }
}

enum PolymarketTradeFee {
  private static let feeRateCap = "0.03"
  private static let feeTaperMultiplier = "0.14"

  /// RN `calculateTradeFeeUsd`: the Rainbow trade fee for one executed notional at one price (USD string, 6 dp truncated).
  static func calculateTradeFeeUsd(notionalUsd: String, price: String) throws -> String {
    SafeMath.trimTrailingZeros(try SafeMath.truncateToDecimals(try SafeMath.mul(notionalUsd, try calculateFeeRate(price)), PolymarketConfig.pusdDecimals))
  }

  /// RN `calculateFeeToCollectUsd` with `PolymarketOrderAmounts` flattened to `tokens`/`usd` strings.
  static func calculateFeeToCollectUsd(tokens: String, usd: String, quotedFeeUsd: String) throws -> String {
    if try !SafeMath.greaterThan(quotedFeeUsd, "0") { return "0" }
    let fee = try calculateMatchedTradeFeeUsd(tokens: tokens, usd: usd)
    return try SafeMath.lessThan(fee, quotedFeeUsd) ? fee : quotedFeeUsd
  }

  private static func calculateFeeRate(_ price: String) throws -> String {
    let taperDistance = try SafeMath.sub("1", price)
    if try !SafeMath.greaterThan(taperDistance, "0") { return "0" }

    let taperRate = try SafeMath.mul(feeTaperMultiplier, taperDistance)
    return try SafeMath.lessThan(taperRate, feeRateCap) ? taperRate : feeRateCap
  }

  private static func calculateMatchedTradeFeeUsd(tokens: String, usd: String) throws -> String {
    if try !SafeMath.greaterThan(tokens, "0") || !SafeMath.greaterThan(usd, "0") { return "0" }
    return try calculateTradeFeeUsd(notionalUsd: usd, price: SafeMath.div(usd, tokens))
  }
}
