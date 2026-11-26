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
  enum Source { case slider, numberpad }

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
  private(set) var tokens: PolymarketWithdrawalTokenNetworks?
  private(set) var networks: [BackendNetwork] = []
  private(set) var selectedChainID = PolymarketWithdrawalConfig.persistedChainID
  private(set) var quote: QuoteState = .idle
  private(set) var quoteUpdatedAt: Date?
  private(set) var isSubmitting = false
  var alert: AlertContent?
  private var source: Source = .slider

  private static let posix = Locale(identifier: "en_US_POSIX")
  private static let quoteStaleAfter: TimeInterval = 30

  // MARK: Derived values

  /// Balance as the plain decimal string RN keeps (`getBalance()`).
  var balanceText: String? { balance.map { Self.plain($0) } }

  /// The amount submitted: the exact balance at max, else the typed/slider amount (`isAtMax ? balance : displayedAmount`).
  var effectiveAmountText: String {
    if isAtMax, let balanceText { return balanceText }
    return Self.sanitize(amountText)
  }

  var inputError: InputError? {
    guard let balance else { return nil }
    let amount = Self.parse(effectiveAmountText)
    if amount == 0 { return .zero }
    if amount > balance { return .overBalance }
    return nil
  }

  /// `$` + addCommasToNumber(displayedAmount, '0'); `$0` for empty or zero.
  var formattedAmount: String {
    if amountText.isEmpty || amountText == "0" { return "$0" }
    return "$" + Self.addCommas(amountText)
  }

  /// formatBalance: `$1,234.56`.
  var formattedBalance: String? {
    balance.map { "$" + Self.addCommas(Self.fixed($0, places: PolymarketWithdrawalConfig.amountDecimals)) }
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

  /// usePolymarketBalanceStore query: one read per wallet (no refetch interval); a failed read is retried. After a withdrawal
  /// RN applies no optimistic change, only the forced refetch that `submit` triggers once the transaction confirmed.
  func refreshBalance() async {
    guard let address = wallet?.address else { return }
    while !Task.isCancelled {
      do {
        let value = try await PolymarketWithdrawalBalance.available(of: address)
        guard !Task.isCancelled else { return }
        setBalance(value)
        return
      } catch {
        if Task.isCancelled { return }
        Log.warn("[polymarket] withdrawal balance unavailable: \(error.localizedDescription)")
      }
      try? await Task.sleep(for: .seconds(10))
    }
  }

  /// createTokenNetworksStore.
  func loadTokens() async {
    while !Task.isCancelled, tokens == nil {
      do {
        if let fetched = try await PolymarketWithdrawalTokenNetworks.fetch() {
          tokens = fetched
          return
        }
      } catch {
        if Task.isCancelled { return }
        Log.warn("[polymarket] withdrawal token networks unavailable: \(error.localizedDescription)")
      }
      try? await Task.sleep(for: .seconds(10))
    }
  }

  /// Backend networks (bundled snapshot first, then the live list) for chain labels and badges.
  func loadNetworks() async {
    if networks.isEmpty, let bundled = try? BackendNetworksClient.bundledNetworks() { networks = bundled }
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
    let result = Self.valueFromProgress(sliderProgress, balance: balance ?? 0)
    amountText = result.amount
    isAtMax = result.isMax
  }

  /// Slider drag. `progress` is 0...100.
  func applySlider(_ progress: Double) {
    source = .slider
    sliderProgress = progress
    applyProgress()
  }

  /// handlePressMaxWorklet
  func pressMax() {
    guard let balance, balance > 0 else { return }
    if Self.parse(amountText) == balance { return }
    applySlider(PolymarketWithdrawalConfig.sliderMax)
  }

  /// NumberPad applyKey with `{ allowDecimals: true, maxDecimals: 2 }`; the slider follows the typed amount.
  func type(_ key: String) {
    let current = Self.sanitize(amountText)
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

    source = .numberpad
    amountText = next
    isAtMax = false
    sliderProgress = Self.progress(amount: Self.sanitize(next), balance: balance ?? 0)
  }

  // MARK: Slider math (utils/sliderWorklets.ts)

  /// valueFromSliderProgress(progress, balance, 2)
  static func valueFromProgress(_ progress: Double, balance: Decimal) -> (amount: String, isMax: Bool) {
    let places = PolymarketWithdrawalConfig.amountDecimals
    let max = PolymarketWithdrawalConfig.sliderMax
    if progress == 0 || balance == 0 { return ("0", false) }
    let clamped = Swift.min(max, Swift.max(0, progress))
    if clamped >= max { return (fixed(balance, places: places), true) }
    return (fixed(balance * Decimal(clamped / max), places: places), false)
  }

  /// sliderProgressFromAmount
  static func progress(amount: String, balance: Decimal) -> Double {
    guard balance > 0 else { return 0 }
    let ratio = NSDecimalNumber(decimal: parse(amount) / balance).doubleValue * PolymarketWithdrawalConfig.sliderMax
    return ratio.isFinite ? Swift.min(PolymarketWithdrawalConfig.sliderMax, Swift.max(0, ratio)) : 0
  }

  /// sanitizeAmount
  static func sanitize(_ text: String) -> String {
    let cleaned = String(text.filter { $0.isASCII && ($0.isNumber || $0 == ".") })
    return cleaned.isEmpty ? "0" : cleaned
  }

  static func parse(_ text: String) -> Decimal {
    var cleaned = text.replacingOccurrences(of: ",", with: "")
    if cleaned.hasSuffix(".") { cleaned.removeLast() }
    return Decimal(string: cleaned, locale: posix) ?? 0
  }

  static func plain(_ value: Decimal) -> String { AmountFormatting.plainString(value) }

  /// toFixedWorklet: round half up to `places`, always showing `places` decimals.
  static func fixed(_ value: Decimal, places: Int) -> String {
    var input = value
    var output = Decimal()
    NSDecimalRound(&output, &input, places, .plain)
    let text = AmountFormatting.plainString(output)
    guard places > 0 else { return text }
    let current = text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
    if current >= places { return text }
    return (text.contains(".") ? text : text + ".") + String(repeating: "0", count: places - current)
  }

  /// addCommasToNumber: grouping only from 1,000, keeping a typed trailing ".".
  static func addCommas(_ text: String) -> String {
    guard parse(text) >= 1000 else { return text }
    let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    guard let integer = parts.first else { return text }
    var grouped = ""
    for (offset, character) in integer.reversed().enumerated() {
      if offset > 0 && offset % 3 == 0 { grouped.append(",") }
      grouped.append(character)
    }
    let head = String(grouped.reversed())
    return parts.count > 1 ? head + "." + parts[1] : head
  }

  // MARK: Quote

  /// createWithdrawalQuoteStore: keeps `quote` for the current amount, chain and wallet; refreshes every 15s (staleTime).
  func refreshQuote(owner: String?) async {
    guard route.requiresQuote, let wallet, let owner, let buyToken, let balance else {
      quote = .idle
      return
    }
    let amount = effectiveAmountText
    let value = Self.parse(amount)
    guard value > 0 else {
      quote = .idle
      return
    }
    if value > balance {
      quote = .insufficientBalance
      return
    }
    quote = .loading
    quoteUpdatedAt = nil
    let chainID = selectedChainID
    do {
      try await Task.sleep(for: .milliseconds(200))
      while !Task.isCancelled {
        await fetchQuote(proxy: wallet.address, recipient: owner, buyToken: buyToken, chainID: chainID, amount: amount)
        try await Task.sleep(for: .seconds(15))
      }
    } catch {
      return
    }
  }

  private func fetchQuote(proxy: String, recipient: String, buyToken: String, chainID: Int, amount: String) async {
    do {
      let result = try await PolymarketWithdrawalQuoteClient().quote(
        proxy: proxy, recipient: recipient, buyToken: buyToken, targetChainID: chainID, amount: amount)
      guard !Task.isCancelled else { return }
      if let result {
        quote = .ready(result)
        quoteUpdatedAt = Date()
      } else {
        quote = .failed
      }
    } catch is CancellationError {
      return
    } catch {
      guard !Task.isCancelled else { return }
      Log.warn("[polymarket] withdrawal quote failed: \(error.localizedDescription)")
      quote = .failed
    }
  }

  // MARK: Submit

  /// handleWithdrawal. Returns true when the withdrawal was accepted and the sheet should dismiss.
  func submit(owner: String?, refreshBalance: @escaping @MainActor (String) async -> Void) async -> Bool {
    // 1. Compute and validate the amount.
    let amount = effectiveAmountText
    guard amount != "0", !isSubmitting, let balance, Self.parse(amount) > 0, Self.parse(amount) <= balance else { return false }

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
          withdrawalQuote = try? await PolymarketWithdrawalQuoteClient().quote(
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
