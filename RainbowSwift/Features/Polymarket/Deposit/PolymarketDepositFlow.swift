// Port of src/systems/funding/hooks/useDepositController.ts
// State and behavior of the Polymarket deposit screen. Port of src/systems/funding:
//   hooks/useDepositController.ts   (amount / native value / slider coupling, number pad, max)
//   utils/sliderWorklets.ts         (amountFromSliderProgress, sliderProgressFromAmount)
//   stores/createDepositStore.ts    (computeMaxSwappableAmount)
//   stores/createDepositQuoteStore.ts, createDepositGasStores.ts (quote + gas refresh)
//   hooks/useDepositHandler.ts      (handleDeposit validation and error handling)
//   utils/sourceAsset.ts            (resolveInitialDepositAsset)
import SwiftUI
import UIKit

// Shared amount-entry controller for fixed-source deposits as well as Polymarket.
typealias DepositFlow = PolymarketDepositFlow

@MainActor @Observable
final class PolymarketDepositFlow {
  enum Field { case asset, native }

  enum QuoteState {
    case idle
    case loading
    case ready(PolymarketDepositPlan)
    case readyDirect(DirectQuote)
    case insufficientBalance
    case failed
  }

  /// DepositQuoteStatus mapped for the receive row and submit button.
  enum Status { case zeroAmount, pending, error, insufficientBalance, success }

  struct DirectQuote {
    let gasLimit: Int
    let nativeBalance: Decimal
    let sponsored: Bool
    var sponsoredReview: SponsoredCallsReview? = nil
  }

  typealias DirectQuoteProvider = @MainActor (String, Decimal) async throws -> DirectQuote
  typealias DirectExecutor = @MainActor (String, Decimal) async throws -> Void

  struct AlertContent: Identifiable {
    let id = UUID()
    let title: String
    let message: String
  }

  private(set) var asset: WalletAsset?
  private(set) var amountText = "0"
  private(set) var nativeText = "0"
  private(set) var field: Field = .native
  private(set) var sliderProgress = PolymarketDepositConfig.initialSliderProgress * 100
  private(set) var quote: QuoteState = .idle
  private(set) var quoteUpdatedAt: Date?
  private(set) var gasSuggestions: PolymarketDepositGasSuggestions?
  private(set) var gasLimit: Int?
  private(set) var nativePrice: Double?
  private(set) var recipient: PolymarketWalletDescriptor?
  private(set) var isSubmitting = false
  private(set) var sponsoredReview: SponsoredCallsReview?
  private var sponsoredQuoteKey: String?
  private var sponsoredPreparedAt: Date?
  private(set) var lastInteractionWasSlider = true
  var gasSpeed = PolymarketDepositGasSpeed.fast
  var alert: AlertContent?
  var displayCurrency: NativeCurrency = .usd
  /// Full balance used for the quote when the slider is at Max (amountFromSliderProgress `trueBalance`).
  private var exactAmount: Decimal?
  private var hasConfiguredAsset = false
  private var fixedSourceBalance: Decimal?

  private static let posix = Locale(identifier: "en_US_POSIX")
  private static let sliderMax = 100.0

  // MARK: Derived values

  var decimals: Int { asset?.decimals ?? 18 }
  var price: Decimal { Decimal(asset?.priceUSD ?? 0) }

  /// The amount used for quotes and execution (store `amount`).
  var amount: Decimal { exactAmount ?? Self.parse(amountText) }

  /// Max gas fee in wei for the selected speed (calculateMaxGasFeeWorklet).
  var maxGasFeeWei: Decimal? {
    guard let gasSuggestions, let gasLimit else { return nil }
    return Decimal(gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed)
  }

  /// computeMaxSwappableAmount: native assets reserve the max gas fee.
  var maxSwappable: Decimal {
    guard let asset else { return 0 }
    guard asset.isNativeAsset, sponsoredReview == nil, let fee = maxGasFeeWei else { return fixedSourceBalance ?? asset.amount }
    let result = asset.amount - fee / pow(Decimal(10), asset.decimals)
    return result > 0 ? result : 0
  }

  var inputError: Status? {
    let value = amount
    if value == 0 { return .zeroAmount }
    if value > maxSwappable { return .insufficientBalance }
    return nil
  }

  var status: Status {
    if amount == 0 { return .zeroAmount }
    switch quote {
    case .idle, .loading: return .pending
    case .ready, .readyDirect: return .success
    case .insufficientBalance: return .insufficientBalance
    case .failed: return .error
    }
  }

  var plan: PolymarketDepositPlan? {
    if case .ready(let plan) = quote { return plan }
    return nil
  }

  var directQuote: DirectQuote? {
    if case .readyDirect(let quote) = quote { return quote }
    return nil
  }

  var insufficientDirectGas: Bool {
    guard let quote = directQuote, !quote.sponsored, let fee = maxGasFeeWei else { return false }
    return quote.nativeBalance < fee
  }

  var canSubmitDirect: Bool {
    !isSubmitting && inputError == nil && directQuote != nil && gasSuggestions != nil && !insufficientDirectGas
  }

  /// createAmountToReceiveStore: `~12.34 USDC`.
  var receiveAmountText: String? {
    guard let plan else { return nil }
    let value = AmountFormatting.decimalAmount(raw: plan.buyAmount, decimals: PolymarketDepositConfig.usdcDecimals)
    guard value > 0 else { return nil }
    return "~\(AmountFormatting.grouped(value, fractionDigits: 2)) \(PolymarketDepositConfig.usdcSymbol)"
  }

  /// calculateGasFee: max fee in the native currency; nil until fee, limit and native price are known.
  var estimatedFeeText: String? {
    guard let fee = maxGasFeeWei, let price = nativePrice else { return nil }
    return AmountFormatting.nativeDisplay(fee / pow(Decimal(10), 18) * Decimal(price))
  }

  var primaryText: String { display(field) }
  var secondaryText: String { display(field == .native ? .asset : .native) }

  private func display(_ field: Field) -> String {
    let raw = field == .native ? nativeText : amountText
    let formatted = Self.addCommas(raw.isEmpty ? "0" : raw)
    guard field == .native else { return formatted }
    return displayCurrency.code == "RUB" ? formatted + displayCurrency.symbol : displayCurrency.symbol + formatted
  }

  // MARK: Asset selection

  /// resolveInitialDepositAsset (`getHighestValueAsset({ nativeAsset: 'preferred' })`).
  func configureInitialAsset(from assets: [WalletAsset]?) {
    guard !hasConfiguredAsset, let assets else { return }
    hasConfiguredAsset = true
    let candidates = assets.filter { $0.amount > 0 }
    func highest(_ items: [WalletAsset]) -> WalletAsset? { items.max { $0.nativeValue < $1.nativeValue } }
    guard let initial = highest(candidates.filter(\.isNativeAsset)) ?? highest(candidates) else { return }
    asset = initial
    applySlider(PolymarketDepositConfig.initialSliderProgress * Self.sliderMax)
  }

  func configureFixedSource(_ source: WalletAsset, balance: Decimal) {
    let shouldInitialize = !hasConfiguredAsset
    asset = source
    fixedSourceBalance = max(0, balance)
    hasConfiguredAsset = true
    if shouldInitialize && price <= 0 { field = .asset }
    if shouldInitialize || lastInteractionWasSlider { applySlider(shouldInitialize ? Self.sliderMax : sliderProgress) }
  }

  /// useDepositController `useListen(useWalletsStore.accountAddress)`: the source asset is resolved again for the new account.
  func resetForAccountChange() {
    asset = nil
    fixedSourceBalance = nil
    hasConfiguredAsset = false
    amountText = "0"
    nativeText = "0"
    exactAmount = nil
    sliderProgress = PolymarketDepositConfig.initialSliderProgress * Self.sliderMax
    quote = .idle
    quoteUpdatedAt = nil
    gasSuggestions = nil
    gasLimit = nil
    nativePrice = nil
  }

  /// handleSelectAsset (DepositScreen.tsx:226-262): keep the slider proportion for the new asset.
  func select(_ newAsset: WalletAsset) {
    let currentMax = maxSwappable
    let previous = amount
    let estimated = currentMax > 0 ? NSDecimalNumber(decimal: previous / currentMax * 100).doubleValue : 0
    let previousInteraction = lastInteractionWasSlider
    asset = newAsset
    fixedSourceBalance = nil
    gasLimit = nil
    gasSuggestions = nil
    nativePrice = nil
    quote = .idle
    let progress: Double
    if newAsset.amount == 0 {
      progress = 0
    } else {
      let fallback = PolymarketDepositConfig.initialSliderProgress * Self.sliderMax
      progress = min(Self.sliderMax, max(0, estimated.isFinite && estimated != 0 ? estimated : fallback))
    }
    applySlider(progress)
    lastInteractionWasSlider = previousInteraction
  }

  // MARK: Amount entry

  /// Slider drag / Max / asset switch. `progress` is 0...100 (SLIDER_MAX).
  func applySlider(_ progress: Double) {
    sliderProgress = progress
    lastInteractionWasSlider = true
    let result = Self.amountFromProgress(progress, balance: maxSwappable, price: price, decimals: decimals,
                                         nativeDecimals: displayCurrency.decimals)
    amountText = result.amount
    nativeText = result.native
    exactAmount = result.trueBalance
  }

  /// handlePressMaxWorklet
  func pressMax() {
    guard maxSwappable > 0 else { return }
    if amount == maxSwappable && sliderProgress >= Self.sliderMax { return }
    applySlider(Self.sliderMax)
  }

  func toggleField() {
    field = field == .native ? .asset : .native
  }

  /// useDepositController handleNumberPadChange: the typed field drives the other and the slider.
  func type(_ key: String) {
    guard asset != nil else { return }
    var text = field == .native ? nativeText : amountText
    if text == "0" && key != "." && key != "delete" { text = "" }
    let limit = field == .native ? displayCurrency.decimals : decimals
    switch key {
    case "delete":
      if !text.isEmpty { text.removeLast() }
    case ".":
      guard limit > 0, !text.contains(".") else { return }
      text = text.isEmpty ? "0." : text + "."
    default:
      guard text.count < 78 else { return }
      if let point = text.firstIndex(of: "."), text.distance(from: text.index(after: point), to: text.endIndex) >= limit { return }
      text += key
    }
    if text.isEmpty { text = "0" }
    lastInteractionWasSlider = false
    exactAmount = nil
    switch field {
    case .asset:
      amountText = text
      let value = Self.parse(text)
      nativeText = value == 0 ? "0" : Self.fixed(value * price, places: displayCurrency.decimals, mode: .plain)
    case .native:
      nativeText = text
      let value = Self.parse(text)
      if price > 0, value > 0 {
        amountText = Self.fixed(value / price, places: decimals, mode: .down)
      } else {
        amountText = "0"
      }
    }
    sliderProgress = Self.progress(amount: amount, balance: maxSwappable)
  }

  /// useListen(gasStores.useMaxSwappableAmount): a Max slider follows the changed spendable balance.
  func gasInputsChanged() {
    guard lastInteractionWasSlider, sliderProgress >= Self.sliderMax else { return }
    applySlider(Self.sliderMax)
  }

  // MARK: Slider math (utils/sliderWorklets.ts)

  static func amountFromProgress(_ progress: Double, balance: Decimal, price: Decimal, decimals: Int, nativeDecimals: Int = 2)
    -> (amount: String, native: String, trueBalance: Decimal?) {
    let clamped = min(sliderMax, max(0, progress))
    if progress == 0 || balance == 0 { return ("0", "0", nil) }
    if clamped >= sliderMax {
      let places: Int
      if balance < 1 {
        let order = Int(floor(log10(NSDecimalNumber(decimal: balance).doubleValue)))
        places = min(-order - 1 + 3, 8)
      } else {
        places = min(decimals, 3)
      }
      let display = fixed(balance, places: max(0, places), mode: .down, trimmed: true)
      let native = fixed(parse(display) * price, places: nativeDecimals, mode: .plain)
      return (display, native, balance)
    }
    let raw = balance * Decimal(clamped / sliderMax)
    let formatted = AmountFormatting.significantDecimals(raw, decimals: decimals).replacingOccurrences(of: ",", with: "")
    let native = fixed(parse(formatted) * price, places: nativeDecimals, mode: .plain)
    return (formatted, native, nil)
  }

  static func progress(amount: Decimal, balance: Decimal) -> Double {
    guard balance > 0 else { return 0 }
    let ratio = NSDecimalNumber(decimal: amount / balance).doubleValue * sliderMax
    return ratio.isFinite ? min(sliderMax, max(0, ratio)) : 0
  }

  static func parse(_ text: String) -> Decimal {
    let cleaned = text.replacingOccurrences(of: ",", with: "")
    return Decimal(string: cleaned, locale: posix) ?? 0
  }

  /// toFixedWorklet / truncateToDecimals, as a plain decimal string without trailing separator.
  static func fixed(_ value: Decimal, places: Int, mode: NSDecimalNumber.RoundingMode, trimmed: Bool = false) -> String {
    var input = value
    var output = Decimal()
    NSDecimalRound(&output, &input, places, mode)
    if trimmed { return AmountFormatting.plainString(output) }
    let text = AmountFormatting.plainString(output)
    guard places > 0 else { return text }
    let current = text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
    if current >= places { return text }
    return (text.contains(".") ? text : text + ".") + String(repeating: "0", count: places - current)
  }

  /// addCommasToNumber, keeping a trailing "." and typed zeros.
  static func addCommas(_ text: String) -> String {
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

  // MARK: Wallet resolution, gas and quote refresh

  func loadRecipient(owner: String?) async {
    recipient = nil
    guard let owner else { return }
    do {
      let descriptor = try await PolymarketWalletResolver.descriptor(owner: owner)
      guard !Task.isCancelled else { return }
      recipient = descriptor
    } catch {
      guard !Task.isCancelled else { return }
      Log.warn("[polymarket] deposit wallet unavailable: \(error.localizedDescription)")
    }
  }

  /// Meteorology store (staleTime 12s) and the chain's native price for the fee display.
  func refreshGas(app: AppModel) async {
    guard let chainID = asset?.chainId else { return }
    if let held = app.nativeAssetPrice(chainId: chainID) { nativePrice = held }
    while !Task.isCancelled {
      do {
        let suggestions = try await PolymarketDepositGasSuggestions.fetch(chainID: chainID)
        guard !Task.isCancelled, asset?.chainId == chainID else { return }
        gasSuggestions = suggestions
        gasInputsChanged()
      } catch {
        if Task.isCancelled { return }
        Log.warn("[polymarket] deposit gas unavailable: \(error.localizedDescription)")
      }
      if nativePrice == nil {
        let fetched = await PolymarketDepositNativePrice.fetch(chainID: chainID)
        guard !Task.isCancelled, asset?.chainId == chainID else { return }
        nativePrice = fetched
      }
      try? await Task.sleep(for: .seconds(12))
    }
  }

  /// Keeps `quote` for the current asset, amount and recipient; refreshes every 15s (queryStore staleTime).
  func refreshQuote(owner: String?) async {
    guard let asset, let owner, let recipient else {
      quote = .idle
      return
    }
    let value = amount
    guard value > 0 else {
      quote = .idle
      return
    }
    if value > asset.amount {
      quote = .insufficientBalance
      return
    }
    quote = .loading
    quoteUpdatedAt = nil
    do {
      try await Task.sleep(for: .milliseconds(200))
      while !Task.isCancelled {
        await fetchQuote(owner: owner, recipient: recipient.address, asset: asset, value: value)
        try await Task.sleep(for: .seconds(15))
      }
    } catch {
      return
    }
  }

  // DepositScreen direct-transfer path: quote the exact input and refresh it while visible.
  func refreshDirectQuote(owner: String?, minimum: Decimal, quoteProvider: @escaping DirectQuoteProvider) async {
    guard let owner, asset != nil else { quote = .idle; return }
    let value = amount
    guard value > 0 else { quote = .idle; return }
    guard value <= maxSwappable else { quote = .insufficientBalance; return }
    guard value >= minimum, AmountFormatting.decimalPlaces(value) <= decimals else { quote = .idle; return }
    quote = .loading
    quoteUpdatedAt = nil
    do {
      try await Task.sleep(for: .milliseconds(200))
      while !Task.isCancelled {
        do {
          let result = try await quoteProvider(owner, value)
          guard !Task.isCancelled, !isSubmitting, amount == value else { return }
          gasLimit = result.gasLimit
          quote = .readyDirect(result)
          quoteUpdatedAt = Date()
        } catch {
          guard !Task.isCancelled else { return }
          quote = .failed
        }
        try await Task.sleep(for: .seconds(15))
      }
    } catch { return }
  }

  func submitDirect(app: AppModel, minimum: Decimal, errorTitle: String, insufficientGas: String,
                    quoteProvider: DirectQuoteProvider, execute: DirectExecutor) async -> Bool {
    guard !isSubmitting, let owner = app.account?.address, canSubmitDirect, amount >= minimum else { return false }
    let value = amount
    isSubmitting = true
    defer { isSubmitting = false }
    do {
      let current = try await quoteProvider(owner, value)
      guard app.account?.address == owner, amount == value, value <= maxSwappable,
            let gasSuggestions, current.sponsored ||
              current.nativeBalance >= Decimal(current.gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed) else {
        alert = AlertContent(title: errorTitle, message: insufficientGas)
        return false
      }
      gasLimit = current.gasLimit
      quote = .readyDirect(current)
      quoteUpdatedAt = Date()
      try await execute(owner, value)
      return true
    } catch {
      alert = AlertContent(title: errorTitle, message: error.localizedDescription)
      return false
    }
  }

  private func fetchQuote(owner: String, recipient: String, asset: WalletAsset, value: Decimal) async {
    do {
      let plan = try await PolymarketDepositQuoteClient().plan(owner: owner, recipient: recipient, asset: asset, amount: value)
      guard !Task.isCancelled else { return }
      if let plan {
        quote = .ready(plan)
        quoteUpdatedAt = Date()
      } else {
        quote = .failed
      }
    } catch is CancellationError {
      return
    } catch {
      guard !Task.isCancelled else { return }
      Log.warn("[polymarket] deposit quote failed: \(error.localizedDescription)")
      quote = .failed
    }
  }

  /// createGasLimitFetcher: estimated for the valid quote, the chain default otherwise.
  func refreshGasLimit(owner: String?) async {
    guard let asset else { return }
    guard let plan, let owner, let recipient else {
      gasLimit = PolymarketDepositGasLimit.defaultLimit(chainID: asset.chainId)
      gasInputsChanged()
      return
    }
    let limit = await PolymarketDepositGasLimit.estimate(plan: plan, owner: owner, recipient: recipient.address, asset: asset)
    guard !Task.isCancelled, self.asset?.id == asset.id else { return }
    gasLimit = limit
    gasInputsChanged()
  }

  // depositPreparedCallsStore.ts:33-57 and polymarket/depositConfig.ts:38-46.
  private func sponsorshipKey(account: Account) -> String {
    "\(account.address.lowercased())|\(asset?.id ?? "")|\(amount)|\(recipient?.address.lowercased() ?? "")|\(quoteUpdatedAt?.timeIntervalSince1970 ?? 0)"
  }

  func refreshSponsored(app: AppModel, remoteConfig: RemoteConfigStore) async {
    sponsoredReview = nil
    sponsoredQuoteKey = nil
    sponsoredPreparedAt = nil
    guard remoteConfig.bool("sponsored_polymarket_deposits_enabled"), DelegationStatusClient.enabled(remoteConfig: remoteConfig),
          let account = app.account, !account.isReadOnly, account.ledgerDeviceID == nil,
          DelegationExecutionService.isEnabled(address: account.address),
          let asset, let recipient, let plan else { return }
    let key = sponsorshipKey(account: account)
    do {
      let calls = try await PolymarketDepositExecutor.sponsoredCalls(plan: plan, owner: account.address, recipient: recipient.address, asset: asset)
      let service = DelegationExecutionService(remoteConfig: remoteConfig)
      let review = try await service.prepareSponsoredCalls(account: account, chainId: asset.chainId, calls: calls)
      guard !Task.isCancelled, sponsorshipKey(account: account) == key, app.account?.id == account.id else { return }
      sponsoredReview = review
      sponsoredQuoteKey = review == nil ? nil : key
      sponsoredPreparedAt = review == nil ? nil : Date()
      gasInputsChanged()
    } catch is CancellationError {
      return
    } catch {
      // RN falls back to wallet-paid execution when sponsored preparation fails.
      if !Task.isCancelled { Log.warn("[polymarket] sponsored preparation unavailable: \(error.localizedDescription)") }
    }
  }

  // MARK: Submit

  /// handleDeposit. Returns true when the deposit was submitted and the sheet should dismiss.
  func submit(app: AppModel, remoteConfig: RemoteConfigStore, refreshBalance: @escaping @MainActor () async -> Void) async -> Bool {
    guard let asset, !isSubmitting, let owner = app.account?.address else { return false }
    let value = amount
    guard value > 0 else { return false }
    guard let recipient else {
      alert = AlertContent(title: L.t("perps.deposit.quote_error"), message: L.t("perps.deposit.missing_recipient_error"))
      return false
    }
    guard let gasSuggestions else { return false }
    isSubmitting = true
    defer { isSubmitting = false }
    do {
      // An unusable quote (older than its 15s refresh window) is refetched before anything is signed.
      var current = plan
      if quoteUpdatedAt.map({ Date().timeIntervalSince($0) > 30 }) ?? true {
        current = try await PolymarketDepositQuoteClient().plan(owner: owner, recipient: recipient.address, asset: asset, amount: value)
        if let current { quote = .ready(current); quoteUpdatedAt = Date() }
      }
      guard let current else { return false }
      if let account = app.account, sponsoredQuoteKey != sponsorshipKey(account: account) ||
          (sponsoredPreparedAt.map { Date().timeIntervalSince($0) > 12 } ?? true) {
        await refreshSponsored(app: app, remoteConfig: remoteConfig)
      }

      // submission.prepare(signer): the Polymarket wallet signer is authenticated once up front (loadWallet).
      let signer: PolymarketSigner
      do {
        signer = try await PolymarketSigner.authenticated()
      } catch {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        if app.account?.ledgerDeviceID != nil {
          alert = AlertContent(title: L.t("swap.error_executing_swap"), message: L.t("perps.deposit.unknown_execution_error"))
        }
        return false
      }

      let baseline = try await PolymarketDepositFinalizer.usdcBalance(of: recipient.address)
      let submission: PolymarketDepositExecutor.Submission
      if let review = sponsoredReview, let account = app.account, sponsoredQuoteKey == sponsorshipKey(account: account) {
        let service = DelegationExecutionService(remoteConfig: remoteConfig)
        let status = try await service.execute(review, wallet: app.walletService)
        submission = .init(hash: status.originHash, confirmationChainID: asset.chainId,
                           managedExecutionID: status.executionId, relay: service)
      } else {
        submission = try await PolymarketDepositExecutor.execute(
          plan: current, owner: owner, recipient: recipient.address, asset: asset, fee: gasSuggestions.fee(gasSpeed), signer: signer)
      }
      PolymarketDepositFinalizer.start(submission: submission, wallet: recipient, baseline: baseline, expectedMinimum: current.expectedMinimum,
                                       signer: signer, refresh: refreshBalance)
      return true
    } catch {
      Log.error("[useDepositHandler]: \(error.localizedDescription)")
      alert = AlertContent(title: L.t("swap.error_executing_swap"), message: Self.message(for: error))
      return false
    }
  }

  /// formatThrownDepositExecutionError + errors the RN executors return as messages.
  private static func message(for error: Error) -> String {
    if let error = error as? PolymarketDepositError { return error.localizedDescription }
    let text = error.localizedDescription.lowercased()
    if text.contains("insufficient funds") { return L.t("perps.deposit.insufficient_gas") }
    return L.t("perps.deposit.unknown_execution_error")
  }
}
