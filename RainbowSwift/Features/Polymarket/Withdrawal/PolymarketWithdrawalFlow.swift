// Port of src/systems/funding/hooks/useWithdrawalController.ts
// State and behavior of the Polymarket withdrawal screen, plus (src/systems/funding):
//   hooks/useWithdrawalController.ts  (displayed amount / slider / number pad / max coupling)
//   utils/sliderWorklets.ts           (valueFromSliderProgress, sliderProgressFromAmount)
//   components/NumberPad              (applyKey rules)
//   stores/createWithdrawalQuoteStore.ts (quote params and refresh)
//   hooks/useWithdrawalHandler.ts     (handleWithdrawal validation, execution and error handling)
// and src/features/polymarket/withdrawalConfig.ts (executor).
import SwiftUI
import UIKit

@MainActor @Observable
final class PolymarketWithdrawalFlow {
  /// WithdrawalScreen `inputAmountError`.
  enum InputError { case zero, overBalance }

  enum QuoteState {
    case idle
    case loading
    case ready(PolymarketWithdrawalQuote)
    case insufficientBalance
    case failed
  }

  struct AlertContent: Identifiable {
    let id = UUID()
    let title: String
    let message: String
  }

  /// Available collateral (pUSD + USDC.e), truncated to 2 decimals; nil until the first read (`isInitialLoad`).
  private(set) var balance: Decimal?
  private(set) var amountText = "0"
  /// 0...100
  private(set) var sliderProgress = PolymarketWithdrawalConfig.initialSliderProgress
  private(set) var isAtMax = false
  private(set) var wallet: PolymarketWalletDescriptor?
  private(set) var tokens: TokenNetworkCatalogue?
  private(set) var networks: [BackendNetwork] = []
  private(set) var selectedChainID = PolymarketWithdrawalConfig.persistedChainID
  private(set) var quote: QuoteState = .idle
  private(set) var quoteUpdatedAt: Date?
  private(set) var isSubmitting = false
  var alert: AlertContent?

  private static let quoteStaleAfter: TimeInterval = 30
  private var quoteCache: [String: (quote: PolymarketWithdrawalQuote?, fetchedAt: Date)] = [:]

  // MARK: Derived values

  /// Balance as the plain decimal string RN keeps (`getBalance()`).
  var balanceText: String? { balance.map { FundingWithdrawalAmount.plain($0) } }

  /// The amount submitted: the exact balance at max, else the typed/slider amount (`isAtMax ? balance : displayedAmount`).
  var effectiveAmountText: String {
    if isAtMax, let balanceText { return balanceText }
    return FundingWithdrawalAmount.sanitize(amountText)
  }

  var inputError: InputError? {
    guard let balance else { return nil }
    let amount = FundingWithdrawalAmount.parse(effectiveAmountText)
    if amount == 0 { return .zero }
    if amount > balance { return .overBalance }
    return nil
  }

  /// `$` + addCommasToNumber(displayedAmount, '0'); `$0` for empty or zero.
  var formattedAmount: String {
    if amountText.isEmpty || amountText == "0" { return "$0" }
    return "$" + FundingWithdrawalAmount.addCommas(amountText)
  }

  /// formatBalance: `$1,234.56`.
  var formattedBalance: String? {
    balance.map { "$" + FundingWithdrawalAmount.addCommas(FundingWithdrawalAmount.fixed($0, places: PolymarketWithdrawalConfig.amountDecimals)) }
  }

  /// resolvedBuyTokenAddress: the selected chain's token address (native assets use the quote API placeholder).
  var buyToken: String? {
    guard let address = tokens?.address(forChain: selectedChainID) else { return nil }
    let native = networks.first { $0.id == selectedChainID }?.nativeAsset?.address.lowercased()
    let lowered = address.lowercased()
    if lowered == PolymarketWithdrawalConfig.nativeAddress || lowered == native || lowered == "eth" { return PolymarketWithdrawalConfig.nativeAddress }
    return address
  }

  var route: PolymarketWithdrawalRoute {
    .requirement(buyToken: buyToken, targetChainID: selectedChainID)
  }

  /// computeAvailableChains narrowed to the networks the app supports.
  var availableNetworks: [BackendNetwork] {
    guard let ids = tokens?.availableChainIDs else { return [] }
    return networks.filter { !$0.testnet && ids.contains($0.id) }
  }

  var selectedNetwork: BackendNetwork? { networks.first { $0.id == selectedChainID } }

  // MARK: Loading

  func resetForAccountChange() {
    wallet = nil
    balance = nil
    amountText = "0"
    isAtMax = false
    quote = .idle
    quoteUpdatedAt = nil
  }

  /// getPolymarketWalletDescriptor for the signed-in account.
  func loadWallet(owner: String?) async {
    wallet = nil
    guard let owner else { return }
    do {
      let descriptor = try await PolymarketWalletResolver.descriptor(owner: owner)
      guard !Task.isCancelled else { return }
      wallet = descriptor
    } catch {
      guard !Task.isCancelled else { return }
      Log.warn("[polymarket] withdrawal wallet unavailable: \(error.localizedDescription)")
    }
  }

  /// RN polymarketBalanceStore.ts:75-82 auto-refetches on the 10-second stale timer.
  func refreshBalance() async {
    guard let address = wallet?.address else { return }
    while !Task.isCancelled {
      do {
        let value = try await QueryRetry.run { try await PolymarketWithdrawalBalance.available(of: address) }
        guard !Task.isCancelled else { return }
        setBalance(value)
      } catch {
        if Task.isCancelled { return }
        Log.warn("[polymarket] withdrawal balance unavailable: \(error.localizedDescription)")
      }
      do { try await Task.sleep(for: .seconds(10)) } catch { return }
    }
  }

  /// RN createWithdrawalTokenStore.ts:20-26 auto-refetches on the five-minute stale timer.
  func loadTokens() async {
    while !Task.isCancelled {
      do {
        let fetched = try await QueryRetry.run {
          try await TokenNetworkCatalogue.fetch(address: PolymarketWithdrawalConfig.targetTokenAddress, chainID: PolymarketWithdrawalConfig.targetTokenChainID)
        }
        guard !Task.isCancelled else { return }
        tokens = fetched
      } catch {
        if Task.isCancelled { return }
        Log.warn("[polymarket] withdrawal token networks unavailable: \(error.localizedDescription)")
      }
      do { try await Task.sleep(for: .seconds(300)) } catch { return }
    }
  }

  /// Backend networks (bundled snapshot first, then the live list) for chain labels and badges.
  func loadNetworks() async {
    if networks.isEmpty { networks = BackendNetworksStore.currentNetworks }
    if let fetched = try? await BackendNetworksClient().fetchNetworks(), !fetched.isEmpty, !Task.isCancelled { networks = fetched }
  }

  func selectChain(_ chainID: Int) {
    guard chainID != selectedChainID else { return }
    selectedChainID = chainID
    PolymarketWithdrawalConfig.persistChainID(chainID)
    quote = .idle
    quoteUpdatedAt = nil
  }

  // MARK: Amount entry

  /// useListen(balanceStore): the displayed amount follows the slider for the new balance.
  private func setBalance(_ value: Decimal) {
    guard balance != value else { return }
    balance = value
    applyProgress()
  }

  private func applyProgress() {
    let result = FundingWithdrawalAmount.valueFromProgress(sliderProgress, balance: balance ?? 0)
    amountText = result.amount
    isAtMax = result.isMax
  }

  /// Slider drag. `progress` is 0...100.
  func applySlider(_ progress: Double) {
    sliderProgress = progress
    applyProgress()
  }

  /// handlePressMaxWorklet
  func pressMax() {
    guard let balance, balance > 0 else { return }
    if FundingWithdrawalAmount.parse(amountText) == balance { return }
    applySlider(PolymarketWithdrawalConfig.sliderMax)
  }

  /// NumberPad applyKey with `{ allowDecimals: true, maxDecimals: 2 }`; the slider follows the typed amount.
  func type(_ key: String) {
    let current = FundingWithdrawalAmount.sanitize(amountText)
    var next: String
    switch key {
    case "delete":
      next = current.count > 1 ? String(current.dropLast()) : "0"
    case ".":
      if current.contains(".") { return }
      next = current + "."
    default:
      next = current == "0" ? key : current + key
    }
    if key != "delete", let point = next.firstIndex(of: "."),
       next.distance(from: point, to: next.endIndex) - 1 > PolymarketWithdrawalConfig.amountDecimals { return }

    amountText = next
    isAtMax = false
    sliderProgress = FundingWithdrawalAmount.progress(amount: FundingWithdrawalAmount.sanitize(next), balance: balance ?? 0)
  }


  // MARK: Quote

  /// createWithdrawalQuoteStore: keeps `quote` for the current amount, chain and wallet.
  func refreshQuote(owner: String?) async {
    guard route.requiresQuote, let wallet, let owner, let buyToken, let balance else {
      quote = .idle
      return
    }
    let amount = effectiveAmountText
    let value = FundingWithdrawalAmount.parse(amount)
    guard value > 0 else {
      quote = .idle
      return
    }
    if value > balance {
      quote = .insufficientBalance
      return
    }
    let chainID = selectedChainID
    let key = "\(wallet.address)|\(owner)|\(buyToken)|\(chainID)|\(amount)|\(balance)"
    // RN createWithdrawalQuoteStore.ts:53-65 auto-refetches stale quotes and caches by parameters.
    while !Task.isCancelled {
      if let cached = quoteCache[key], Date().timeIntervalSince(cached.fetchedAt) < 15 {
        if let result = cached.quote {
          quote = .ready(result)
          quoteUpdatedAt = cached.fetchedAt
        } else {
          quote = .failed
          quoteUpdatedAt = nil
        }
        do { try await Task.sleep(for: .seconds(max(0, 15 - Date().timeIntervalSince(cached.fetchedAt)))) } catch { return }
        continue
      }
      quote = .loading
      quoteUpdatedAt = nil
      do {
        let result = try await QueryRetry.run {
          try await PolymarketWithdrawalQuoteClient().quote(
            proxy: wallet.address, recipient: owner, buyToken: buyToken, targetChainID: chainID, amount: amount)
        }
        guard !Task.isCancelled else { return }
        let now = Date()
        quoteCache = quoteCache.filter { now.timeIntervalSince($0.value.fetchedAt) < 30 }
        quoteCache[key] = (result, now)
        if let result {
          quote = .ready(result)
          quoteUpdatedAt = now
        } else {
          quote = .failed
        }
      } catch {
        guard !Task.isCancelled else { return }
        Log.warn("[polymarket] withdrawal quote failed: \(error.localizedDescription)")
        quote = .failed
      }
      do { try await Task.sleep(for: .seconds(15)) } catch { return }
    }
  }

  // MARK: Submit

  /// handleWithdrawal. Returns true when the withdrawal was accepted and the sheet should dismiss.
  func submit(owner: String?, refreshBalance: @escaping @MainActor (String) async -> Void) async -> Bool {
    // 1. Compute and validate the amount.
    let amount = effectiveAmountText
    guard amount != "0", !isSubmitting, let balance, FundingWithdrawalAmount.parse(amount) > 0, FundingWithdrawalAmount.parse(amount) <= balance else { return false }

    // 2. Recipient.
    guard let owner else {
      alert = AlertContent(title: "Error", message: PolymarketWithdrawalError.noWallet.localizedDescription)
      return false
    }

    // 3. Quote, when the route needs one.
    isSubmitting = true
    defer { isSubmitting = false }
    var withdrawalQuote: PolymarketWithdrawalQuote?
    let targetChainID = selectedChainID
    do {
      let proxyWallet = try await descriptor(owner: owner)
      if route.requiresQuote {
        if case .insufficientBalance = quote {
          alert = AlertContent(title: "Error", message: PolymarketWithdrawalError.insufficientBalance.localizedDescription)
          return false
        }
        if case .ready(let ready) = quote, let updated = quoteUpdatedAt, Date().timeIntervalSince(updated) <= Self.quoteStaleAfter,
           ready.targetChainID == targetChainID,
           ready.quote.sellAmount == (try? PolymarketNumber.parseUnits(amount, decimals: PolymarketWithdrawalConfig.usdcDecimals)) {
          withdrawalQuote = ready
        } else if let buyToken {
          withdrawalQuote = try await PolymarketWithdrawalQuoteClient().quote(
            proxy: proxyWallet.address, recipient: owner, buyToken: buyToken, targetChainID: targetChainID, amount: amount)
        }
        guard withdrawalQuote != nil else {
          alert = AlertContent(title: "Error", message: PolymarketWithdrawalError.noValidQuote.localizedDescription)
          return false
        }
      }

      // 4. Execute: the Polymarket wallet signer is authenticated once, then the relayer submits the batch.
      let signer = try await PolymarketSigner.authenticated()
      let submission = try await PolymarketWithdrawalExecutor.execute(
        amount: amount, recipient: owner, wallet: proxyWallet, selectedChainID: targetChainID, quote: withdrawalQuote, signer: signer)

      // useWithdrawalHandler: dismiss now; confirmation and the balance refetch finish in the background.
      Task { @MainActor in
        do {
          try await submission.confirm()
          await refreshBalance(proxyWallet.address)
        } catch {
          Log.warn("[useWithdrawalHandler]: confirmation failed for \(PolymarketWithdrawalConfig.id): \(error.localizedDescription)")
        }
      }
      return true
    } catch {
      UINotificationFeedbackGenerator().notificationOccurred(.error)
      Log.error("[useWithdrawalHandler]: \(PolymarketWithdrawalConfig.id) failed: \(error.localizedDescription)")
      alert = AlertContent(title: "Error Withdrawing", message: error.localizedDescription)
      return false
    }
  }

  private func descriptor(owner: String) async throws -> PolymarketWalletDescriptor {
    if let wallet, wallet.owner.caseInsensitiveCompare(owner) == .orderedSame { return wallet }
    return try await PolymarketWalletResolver.descriptor(owner: owner)
  }
}
