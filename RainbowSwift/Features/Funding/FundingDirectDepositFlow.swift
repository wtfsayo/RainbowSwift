// Port of src/systems/funding/hooks/useDepositController.ts
import SwiftUI

@MainActor @Observable
final class FundingDirectDepositFlow {
  enum Field { case asset, native }
  enum Status { case zeroAmount, pending, error, insufficientBalance, success }
  struct DirectQuote {
    let gasLimit: Int
    let nativeBalance: Decimal
    let sponsored: Bool
    var sponsoredReview: SponsoredCallsReview? = nil
  }
  struct AlertContent: Identifiable {
    let id = UUID()
    let title: String
    let message: String
  }
  private enum QuoteState { case idle, loading, ready(DirectQuote), insufficientBalance, failed }
  typealias DirectQuoteProvider = @MainActor (String, Decimal) async throws -> DirectQuote
  typealias DirectExecutor = @MainActor (String, Decimal) async throws -> Void

  private(set) var asset: WalletAsset?
  private(set) var amountText = "0"
  private(set) var nativeText = "0"
  private(set) var field: Field = .native
  private(set) var sliderProgress = 25.0
  private(set) var gasSuggestions: GasSuggestions?
  private(set) var gasLimit: Int?
  private(set) var nativePrice: Double?
  private(set) var isSubmitting = false
  private var quote: QuoteState = .idle
  private var exactAmount: Decimal?
  private var fixedSourceBalance: Decimal = 0
  private var hasConfiguredAsset = false
  private var lastInteractionWasSlider = true
  var gasSpeed = GasSpeed.fast
  var alert: AlertContent?
  var displayCurrency: NativeCurrency = .usd

  var decimals: Int { asset?.decimals ?? 18 }
  var price: Decimal { Decimal(asset?.priceUSD ?? 0) }
  var amount: Decimal { exactAmount ?? FundingDepositAmount.parse(amountText) }
  var maxGasFeeWei: Decimal? {
    guard let gasSuggestions, let gasLimit else { return nil }
    return Decimal(gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed)
  }
  var maxSwappable: Decimal {
    guard let asset else { return 0 }
    guard asset.isNativeAsset, let fee = maxGasFeeWei else { return fixedSourceBalance }
    return max(0, asset.amount - fee / pow(Decimal(10), asset.decimals))
  }
  var status: Status {
    if amount == 0 { return .zeroAmount }
    switch quote {
    case .idle, .loading: return .pending
    case .ready: return .success
    case .insufficientBalance: return .insufficientBalance
    case .failed: return .error
    }
  }
  var directQuote: DirectQuote? {
    if case .ready(let quote) = quote { return quote }
    return nil
  }
  var insufficientDirectGas: Bool {
    guard let quote = directQuote, !quote.sponsored, let fee = maxGasFeeWei else { return false }
    return quote.nativeBalance < fee
  }
  var canSubmitDirect: Bool {
    !isSubmitting && amount > 0 && amount <= maxSwappable && directQuote != nil && gasSuggestions != nil && !insufficientDirectGas
  }
  var estimatedFeeText: String? {
    guard let fee = maxGasFeeWei, let price = nativePrice else { return nil }
    return AmountFormatting.nativeDisplay(fee / pow(Decimal(10), 18) * Decimal(price), currency: displayCurrency)
  }
  var primaryText: String { display(field) }
  var secondaryText: String { display(field == .native ? .asset : .native) }
  private func display(_ field: Field) -> String {
    let raw = field == .native ? nativeText : amountText
    let formatted = FundingDepositAmount.addCommas(raw.isEmpty ? "0" : raw)
    guard field == .native else { return formatted }
    return displayCurrency.code == "RUB" ? formatted + displayCurrency.symbol : displayCurrency.symbol + formatted
  }
  func resetForAccountChange() {
    asset = nil
    fixedSourceBalance = 0
    hasConfiguredAsset = false
    amountText = "0"
    nativeText = "0"
    exactAmount = nil
    sliderProgress = 25
    quote = .idle
    gasSuggestions = nil
    gasLimit = nil
    nativePrice = nil
  }
  func configureFixedSource(_ source: WalletAsset, balance: Decimal) {
    let initial = !hasConfiguredAsset
    asset = source
    fixedSourceBalance = max(0, balance)
    hasConfiguredAsset = true
    if initial && price <= 0 { field = .asset }
    if initial || lastInteractionWasSlider { applySlider(initial ? 100 : sliderProgress) }
  }
  func applySlider(_ progress: Double) {
    sliderProgress = progress
    lastInteractionWasSlider = true
    let result = FundingDepositAmount.amountFromProgress(progress, balance: maxSwappable, price: price, decimals: decimals, nativeDecimals: displayCurrency.decimals)
    amountText = result.amount
    nativeText = result.native
    exactAmount = result.trueBalance
  }
  func pressMax() {
    guard maxSwappable > 0 else { return }
    if amount == maxSwappable && sliderProgress >= 100 { return }
    applySlider(100)
  }
  func toggleField() { field = field == .native ? .asset : .native }
  func type(_ key: String) {
    guard asset != nil else { return }
    let current = field == .native ? nativeText : amountText
    let limit = field == .native ? displayCurrency.decimals : decimals
    guard let text = FundingDepositAmount.applyingKey(key, to: current, decimals: limit) else { return }
    lastInteractionWasSlider = false
    exactAmount = nil
    let value = FundingDepositAmount.parse(text)
    if field == .asset {
      amountText = text
      nativeText = value == 0 ? "0" : FundingDepositAmount.fixed(value * price, places: displayCurrency.decimals, mode: .plain)
    } else {
      nativeText = text
      amountText = price > 0 && value > 0 ? FundingDepositAmount.fixed(value / price, places: decimals, mode: .down) : "0"
    }
    sliderProgress = FundingDepositAmount.progress(amount: amount, balance: maxSwappable)
  }
  func refreshGas(app: AppModel) async {
    guard let chainID = asset?.chainId else { return }
    if let held = app.assetStore.nativeAssetPrice(chainId: chainID) { nativePrice = held }
    while !Task.isCancelled {
      do {
        let suggestions = try await GasSuggestions.fetch(chainID: chainID)
        guard !Task.isCancelled, asset?.chainId == chainID else { return }
        gasSuggestions = suggestions
        if lastInteractionWasSlider && sliderProgress >= 100 { applySlider(100) }
      } catch {
        if Task.isCancelled { return }
        Log.warn("[funding] deposit gas unavailable: \(error.localizedDescription)")
      }
      if nativePrice == nil {
        let fetched = await GasNativePrice.fetch(chainID: chainID)
        guard !Task.isCancelled, asset?.chainId == chainID else { return }
        nativePrice = fetched
      }
      // RN createDepositGasStores.ts:97 uses a 12-second gas staleness window.
      try? await Task.sleep(for: .seconds(12))
    }
  }
  func refreshDirectQuote(owner: String?, minimum: Decimal, quoteProvider: @escaping DirectQuoteProvider) async {
    guard let owner, asset != nil else { quote = .idle; return }
    let value = amount
    guard value > 0 else { quote = .idle; return }
    guard value <= maxSwappable else { quote = .insufficientBalance; return }
    guard value >= minimum, AmountFormatting.decimalPlaces(value) <= decimals else { quote = .idle; return }
    quote = .loading
    do {
      // RN useDepositController.ts:102 debounces amount changes by 200 ms.
      try await Task.sleep(for: .milliseconds(200))
      while !Task.isCancelled {
        do {
          let result = try await quoteProvider(owner, value)
          guard !Task.isCancelled, !isSubmitting, amount == value else { return }
          gasLimit = result.gasLimit
          quote = .ready(result)
        } catch {
          guard !Task.isCancelled else { return }
          quote = .failed
        }
        // RN createDepositQuoteStore.ts:53 uses a 15-second quote staleness window.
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
            let gasSuggestions, current.sponsored || current.nativeBalance >= Decimal(current.gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed) else {
        alert = AlertContent(title: errorTitle, message: insufficientGas)
        return false
      }
      gasLimit = current.gasLimit
      quote = .ready(current)
      try await execute(owner, value)
      return true
    } catch {
      alert = AlertContent(title: errorTitle, message: error.localizedDescription)
      return false
    }
  }
}
