// Port of src/__swaps__/screens/Swap/Swap.tsx
// Page (iOS screen-corner radius, clipped)
// ├── SwapNavbar
// ├── input asset bubble (width screen−24, height 104, radius 30)
// │   └── icon, amount, asset selector; native value and balance (stack 16)
// ├── FlipButton (30 × 30, radius 15)
// ├── output asset bubble (width screen−24, height 104, radius 30)
// ├── slider (height 16, width screen−40), keyboard (height 209)
// └── review panel (height 412), gas panel (height 274), hold action (400 ms)
import SwiftUI
import UIKit

private struct SwapAsset: Identifiable {
  let address: String
  let walletAsset: WalletAsset?
  let symbol: String
  let name: String
  let decimals: Int
  let chainId: Int
  let icon: URL?
  let balance: Decimal?
  let priceUSD: Decimal?
  var id: String { "\(chainId):\(address.lowercased())" }
  var quoteAddress: String { address.lowercased() == "eth" ? "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE" : address }

  init(_ asset: WalletAsset) {
    walletAsset = asset
    address = asset.isNativeAsset ? "eth" : asset.address
    symbol = asset.symbol
    name = asset.name
    chainId = asset.chainId
    decimals = asset.decimals
    icon = asset.iconURL
    balance = asset.amount
    priceUSD = asset.priceUSD.map { Decimal($0) }
  }
}

private enum SwapEntry { case inputAmount, inputNative, outputAmount, outputNative }

private struct SwapGasSettings {
  var speed: SendGasSpeed = .fast
  var customFee: (base: Decimal, priority: Decimal)?
  var legacyGasPrice: Decimal?
}

struct SwapScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @AppStorage("experimental.Degen Mode") private var degenFeature = false
  @AppStorage("experimental.RNBW Rewards") private var rewardsFeature = false
  @AppStorage("swaps.degenMode") private var degenMode = true
  @AppStorage("swaps.preferredNetwork") private var preferredNetwork = 0
  @AppStorage("nativeCurrency") private var currencyCode = NativeCurrency.usd.code
  /// Explicit params when pushed over another sheet (expanded asset); app-level presentations use `router.swapPrefill`.
  private let prefill: SwapPrefill?
  private let onSubmitted: (() -> Void)?

  init(prefill: SwapPrefill? = nil, onSubmitted: (() -> Void)? = nil) {
    self.prefill = prefill
    self.onSubmitted = onSubmitted
  }

  @Environment(\.panModalDismiss) private var dismiss
  @State private var sell: SwapAsset?
  @State private var initialized = false
  @State private var buy: SwapAsset?
  @State private var amount = ""
  @State private var amountFromSlider = false
  @State private var sliderDerivedAmount: String?
  @State private var sliderFraction = 0.5
  @State private var nativeAmount = ""
  @State private var outputAmount = ""
  @State private var outputNativeAmount = ""
  @State private var inputAssetPrice: Decimal?
  @State private var outputAssetPrice: Decimal?
  @State private var focusedEntry: SwapEntry = .inputAmount
  @State private var entryMethod: SwapEntry = .inputAmount
  @State private var rateIndex = 0
  @State private var flipRotation = 0.0
  @Namespace private var panelNamespace
  @State private var sliderDragging = false
  @State private var holdingSwap = false
  @GestureState private var dismissDragOffset: CGFloat = 0
  @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.35, dampingFraction: 0.8))) private var panelDragOffset: CGFloat = 0
  @GestureState private var panelDragActive = false
  @State private var panelDragStart: CGFloat?
  @State private var slippageTenths = AppEnvironment.isTest ? 1000 : 10
  @State private var quote: SwapQuote?
  @State private var quoteRequestID = ""
  @State private var quoteFetchID: UUID?
  @State private var error: String?
  @State private var quoteErrorCode: Int?
  @State private var rewardsEstimate: RewardsEstimate?
  @State private var showingRewardsEstimate = false
  @State private var searchingSell: Bool? = false
  @State private var searchFocused = false
  @State private var reviewing = false
  @State private var showingSettings = false
  @State private var choosingPreferredNetwork = false
  @State private var showingWallets = false
  @State private var extractedBuyColor: Color?
  @State private var networks = (try? BackendNetworksClient.bundledNetworks()) ?? []
  @State private var executing = false
  @State private var explain: ExplainType?
  @State private var transactionHash: String?
  @State private var quoteUpdatedAt: Date?
  @State private var atomicReview: DelegationCallsReview?
  @State private var atomicReviewKey: String?
  @State private var willDelegate = false
  @State private var nativeGasReserve: Decimal?
  @State private var nativeGasFeeRange: (lower: Decimal, upper: Decimal)?
  @State private var gasSuggestions: SendGasSuggestions?
  @Environment(\.colorScheme) private var colorScheme
  @State private var gasSettingsByChain: [Int: SwapGasSettings] = {
    let speeds = UserDefaults.standard.dictionary(forKey: "preferred gas speed") ?? [:]
    return speeds.reduce(into: [:]) { settings, entry in
      guard let chainId = Int(entry.key), let rawSpeed = entry.value as? String,
            let speed = SendGasSpeed(rawValue: rawSpeed) else { return }
      settings[chainId] = SwapGasSettings(speed: speed)
    }
  }()
  @State private var gasLimit: Int?
  @State private var editingGas = false
  @State private var draftGasSpeed: SendGasSpeed = .fast
  @State private var draftCustomFee: (base: Decimal, priority: Decimal)?
  @State private var draftLegacyGasPrice: Decimal?
  @State private var gasPanelEdited = false

  private var gasSettings: SwapGasSettings {
    gasSettingsByChain[sell?.chainId ?? 1] ?? SwapGasSettings()
  }
  private var gasSpeed: SendGasSpeed {
    let settings = gasSettings
    if settings.speed == .custom && settings.customFee == nil && settings.legacyGasPrice == nil {
      return .fast
    }
    return settings.speed
  }
  private var customFee: (base: Decimal, priority: Decimal)? { gasSettings.customFee }
  private var legacyGasPrice: Decimal? { gasSettings.legacyGasPrice }

  private func setGasSettings(_ settings: SwapGasSettings, for chainId: Int) {
    gasSettingsByChain[chainId] = settings
    var speeds = UserDefaults.standard.dictionary(forKey: "preferred gas speed") ?? [:]
    speeds[String(chainId)] = settings.speed.rawValue
    UserDefaults.standard.set(speeds, forKey: "preferred gas speed")
  }

  private var sellAmount: Decimal? {
    if entryMethod == .outputAmount || entryMethod == .outputNative {
      guard let quote, let sell else { return nil }
      return AmountFormatting.decimalAmount(raw: quote.sellAmount, decimals: sell.decimals)
    }
    let text = entryMethod == .inputNative ? nativeAmount : amount
    guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    guard entryMethod == .inputNative else { return value }
    guard let price = inputNativePrice, price > 0 else { return nil }
    var converted = value / price
    var rounded = Decimal()
    NSDecimalRound(&rounded, &converted, sell?.decimals ?? 18, .down)
    return rounded
  }

  private var requestedOutput: Decimal? {
    let text = entryMethod == .outputNative ? outputNativeAmount : outputAmount
    guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    guard entryMethod == .outputNative else { return value }
    guard let price = outputNativePrice, price > 0 else { return nil }
    var converted = value / price
    var rounded = Decimal()
    NSDecimalRound(&rounded, &converted, buy?.decimals ?? 18, .down)
    return rounded
  }

  private var quotedOutput: Decimal? {
    guard let quote, let buy else { return nil }
    return AmountFormatting.decimalAmount(raw: quote.buyAmount, decimals: buy.decimals)
  }

  private var hasEnoughBalance: Bool {
    guard let value = sellAmount, let balance = sell?.balance else { return false }
    return value <= balance
  }

  private var maxSwappable: Decimal? {
    guard let sell, let balance = sell.balance else { return nil }
    guard sell.quoteAddress.lowercased() == SwapSigner.native else { return balance }
    guard let nativeGasReserve else { return balance }
    return max(0, balance - nativeGasReserve)
  }

  private var reserveInputsID: String {
    let fee = gasSpeed == .custom
      ? (legacyGasPrice ?? customFee.map { $0.base + $0.priority })
      : gasSuggestions.map { $0.maxFee(for: gasSpeed) }
    return "\(sell?.id ?? "")|\(gasLimit ?? 0)|\(fee.map(AmountFormatting.plainString) ?? "")"
  }

  private var quoteInputsID: String { "\(sell?.id ?? "")|\(buy?.id ?? "")|\(amount)|\(nativeAmount)|\(outputAmount)|\(outputNativeAmount)|\(entryMethod)|\(slippageTenths)|\(app.account?.address ?? "")|\(currencyCode)|\(inputAssetPrice.map(AmountFormatting.plainString) ?? "")|\(outputAssetPrice.map(AmountFormatting.plainString) ?? "")" }
  private var requestID: String { "\(quoteInputsID)|\(sliderDragging)|\(holdingSwap)" }
  private var quoteIsCurrent: Bool {
    quote != nil && quoteRequestID == quoteInputsID && quoteFetchID == nil && !sliderDragging
  }
  private var isBridging: Bool {
    guard let sell, let buy, let address = sell.walletAsset?.networks?[buy.chainId] else { return false }
    return address == buy.address
  }

  private var selectedCurrency: NativeCurrency {
    NativeCurrency.all.first { $0.code == currencyCode } ?? .usd
  }

  private func quotePrice(_ asset: SwapAsset?, primary: SwapQuote.QuoteAsset?, secondary: SwapQuote.QuoteAsset?) -> Decimal? {
    guard let asset else { return nil }
    func matchingPrice(_ quoted: SwapQuote.QuoteAsset?) -> Decimal? {
      guard let quoted, let chain = quoted.chainId?.value, chain == asset.chainId,
            quoted.networks?[String(chain)]?.address.lowercased() == (asset.walletAsset?.address ?? asset.address).lowercased(),
            let price = quoted.price?.value, price != 0 else { return nil }
      return price
    }
    return matchingPrice(primary) ?? matchingPrice(secondary)
  }

  private var inputNativePrice: Decimal? {
    quotePrice(sell, primary: quote?.sellTokenAsset, secondary: quote?.buyTokenAsset) ?? inputAssetPrice
  }

  private var outputNativePrice: Decimal? {
    quotePrice(buy, primary: quote?.buyTokenAsset, secondary: quote?.sellTokenAsset) ?? outputAssetPrice
  }

  private func fetchNativePrice(_ asset: SwapAsset?) async -> Decimal? {
    guard let asset else { return nil }
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { price { value } } }"
    guard let token = try? await ExternalTokenCache.fetch(address: asset.address, chainID: asset.chainId, currency: currencyCode, query: query),
          let price = token["price"] as? [String: Any], let value = price["value"] as? NSNumber else { return nil }
    return value.decimalValue
  }
  private var swapWarning: (title: String, subtitle: String, color: Color)? {
    guard sell != nil, buy != nil, (sellAmount ?? 0) > 0 || (requestedOutput ?? 0) > 0 else { return nil }
    if let code = quoteErrorCode {
      let key: String
      switch code {
      case 502: key = "insufficient_liquidity"
      case 503: key = "fee_on_transfer"
      case 504: key = "no_route_found"
      default: key = "no_quote_available"
      }
      return (L.t("exchange.quote_errors.\(key)"), "", RColor.labelTertiary)
    }
    guard quoteIsCurrent, let quote, let input = sellAmount, let output = quotedOutput else { return nil }
    guard let inputPrice = inputNativePrice, inputPrice > 0, let outputPrice = outputNativePrice, outputPrice > 0 else {
      return (L.t("exchange.price_impact.unknown_price.title"), L.t("exchange.price_impact.unknown_price.description"), RColor.negative)
    }
    let inputValue = input * inputPrice
    let impact = inputValue - output * outputPrice
    if inputValue > 0, impact / inputValue >= Decimal(string: "0.05")! {
      let severe = impact / inputValue >= Decimal(string: "0.10")!
      return (L.t("exchange.price_impact.you_are_losing_prefix") + " " + AmountFormatting.nativeDisplay(impact, currency: selectedCurrency),
              L.t("exchange.price_impact.small_market_try_smaller_amount"), severe ? RColor.negative : RColor.Legacy.orange)
    }
    if let seconds = quote.routes?.first?.serviceTime, seconds >= 3600 {
      let hours = Int(seconds / 3600)
      let unit = L.t(hours == 1 ? "time.hours.long.singular" : "time.hours.long.plural")
      return (L.t("exchange.price_impact.long_wait.title"),
              L.t("exchange.price_impact.long_wait.description_prefix") + " >\(hours) \(unit)", RColor.Legacy.orange)
    }
    return nil
  }

  private var rewardsVisible: Bool {
    (rewardsFeature || remoteConfig.bool("rnbw_rewards_enabled")) && quoteIsCurrent && rewardsEstimate?.eligible == true
  }

  private var rewardsAmount: String {
    guard let estimate = rewardsEstimate else { return "" }
    var value = AmountFormatting.decimalAmount(raw: estimate.rewardRnbw, decimals: estimate.decimals)
    if value > 0 && value < Decimal(string: "0.01")! { return "<0.01" }
    var truncated = Decimal()
    NSDecimalRound(&truncated, &value, 1, .down)
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }

  private func loadRewardsEstimate() async {
    rewardsEstimate = nil
    guard rewardsFeature || remoteConfig.bool("rnbw_rewards_enabled"), quoteIsCurrent,
          let quote, let owner = app.account?.address, let router = quote.to, let fee = quote.fee,
          let feeAsset = quote.feeTokenAsset, let feeChain = feeAsset.chainId?.value,
          let feeAddress = feeAsset.networks?[String(feeChain)]?.address, let decimals = feeAsset.decimals,
          let sellChain = quote.sellTokenAsset?.chainId?.value, let buyChain = quote.buyTokenAsset?.chainId?.value else { return }
    let payload = RewardsEstimatePayload(currency: currencyCode, walletAddress: owner,
      swap: .init(feeRaw: fee, feeToken: .init(address: feeAddress, chainId: String(feeChain)),
        feeTokenDecimals: decimals, inputToken: .init(address: quote.sellTokenAddress, chainId: String(sellChain)),
        outputToken: .init(address: quote.buyTokenAddress, chainId: String(buyChain)), targetRouter: router))
    let estimate = try? await RewardsStore().estimate(payload)
    if !Task.isCancelled { rewardsEstimate = estimate }
  }
  private var outputQuotesDisabled: Bool {
    guard let sell, let buy else { return false }
    guard let support = networks.first(where: { $0.id == sell.chainId })?.enabledServices?.swap else { return true }
    return sell.chainId == buy.chainId ? !support.swapExactOutput : !support.bridgeExactOutput
  }

  private var isSponsored: Bool {
    guard atomicReviewKey == atomicKey, case .managed = atomicReview else { return false }
    return true
  }

  private func focusOutput(_ entry: SwapEntry) {
    guard outputQuotesDisabled, let sell, let buy else {
      focusedEntry = entry
      return
    }
    func network(_ id: Int) -> ExplainNetwork? {
      networks.first(where: { $0.id == id }).map {
        ExplainNetwork(name: $0.label, icon: $0.icons?.badgeURL.flatMap(URL.init(string:)))
      }
    }
    explain = .outputDisabled(input: sell.symbol, output: buy.symbol, from: network(sell.chainId),
      to: network(buy.chainId), crossChain: sell.chainId != buy.chainId, bridge: sell.symbol == buy.symbol)
  }
  private var canOpenReview: Bool {
    !degenMode && quote != nil && quoteRequestID == quoteInputsID && !sliderDragging &&
      error == nil && hasEnoughBalance && app.account?.isReadOnly == false
  }
  private var atomicKey: String {
    "\(quoteInputsID)|\(quoteUpdatedAt?.timeIntervalSince1970 ?? 0)|\(app.account?.id.uuidString ?? "")"
  }

  private var sellColor: Color { assetColor(sell) }
  private var buyColor: Color { assetColor(buy, fallback: extractedBuyColor) }
  private var rewardsTaskID: String {
    let updated: Double = quoteUpdatedAt?.timeIntervalSince1970 ?? 0
    return "\(updated)|\(currencyCode)|\(rewardsFeature)|\(remoteConfig.bool("rnbw_rewards_enabled"))"
  }
  private func loadGasSuggestions() async {
    gasSuggestions = nil
    let chainId = sell?.chainId
    let network: TransferNetwork = TransferNetwork.broadcasting(chainId: chainId ?? 1) ?? .mainnet
    do {
      let suggestions = try await SendGasSuggestions.fetch(network: network)
      if !Task.isCancelled && sell?.chainId == chainId { gasSuggestions = suggestions }
    }
    catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }
  private func loadInputNativePrice() async {
    inputAssetPrice = sell?.walletAsset?.nativePrice
    guard inputAssetPrice == nil || inputAssetPrice == 0 else { return }
    let price = await fetchNativePrice(sell)
    if !Task.isCancelled { inputAssetPrice = price }
  }
  private func loadOutputNativePrice() async {
    outputAssetPrice = buy?.walletAsset?.nativePrice
    guard outputAssetPrice == nil || outputAssetPrice == 0 else { return }
    let price = await fetchNativePrice(buy)
    if !Task.isCancelled { outputAssetPrice = price }
  }
  /// FlipButton.tsx:190 — 32pt output-colored spinner while a quote is fetching.
  @ViewBuilder private var flipSpinner: some View {
    if quoteFetchID != nil {
      TimelineView(.animation) { context in
        let angle: Double = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.5) * 720
        Image("SwapSpinner").renderingMode(.template).resizable()
          .foregroundStyle(buyColor).frame(width: 32, height: 32)
          .rotationEffect(.degrees(angle))
      }
      .frame(width: 32, height: 32)
      .transition(.opacity)
      .allowsHitTesting(false)
    }
  }
  private var reviewActionTitle: String {
    if sell == nil || buy == nil { return L.t("swap.actions.select_token") }
    if (sellAmount ?? 0) <= 0 { return L.t("swap.actions.enter_amount") }
    if !hasEnoughBalance { return L.t("swap.actions.insufficient_funds") }
    if error != nil { return L.t("swap.actions.quote_error") }
    if quote == nil || quoteFetchID != nil { return L.t("swap.actions.fetching_prices") }
    return L.t("swap.actions.review")
  }
  private var reviewButtonLabel: some View {
    let dark = colorScheme == .dark
    return ZStack(alignment: .leading) {
      RText(reviewActionTitle, .title20, weight: .heavy, color: buyActionTextColor)
        .frame(maxWidth: .infinity)
      if quote != nil && quoteFetchID == nil {
        RText("􀕹", RainbowType(size: 20, lineHeight: 24, tracking: 0, weight: .heavy), color: buyActionTextColor).padding(.leading, 20)
      }
    }
    .frame(height: 48).background(buyColor, in: Capsule())
    .shadow(color: buyColor.opacity(dark ? 0.2 : 0.36), radius: dark ? 26 : 15, y: dark ? 13 : 10)
  }

  // swaps.ts:69-101; tokens without metadata use their image's dominant color.
  private func assetColor(_ asset: SwapAsset?, fallback: Color? = nil) -> Color {
    if asset?.walletAsset?.isNativeAsset == true && asset?.chainId == 1 {
      return Color(hex: colorScheme == .dark ? 0x677483 : 0x25292E)
    }
    guard let value = asset?.walletAsset?.primaryColor?.trimmingCharacters(in: CharacterSet(charactersIn: "#")),
          let hex = UInt32(value, radix: 16), value.count == 6 else {
      return fallback ?? Color(hex: colorScheme == .dark ? 0x677483 : 0x25292E)
    }
    if hex == 0x25292E { return Color(hex: colorScheme == .dark ? 0x677483 : hex) }
    let color = Color(hex: hex)
    guard colorScheme == .dark else { return color }
    let components = [Double((hex >> 16) & 255), Double((hex >> 8) & 255), Double(hex & 255)].map { component in
      let value = component / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    let contrast = (0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2] + 0.05) / 0.05
    guard contrast < 3 else { return color }
    // RN does this HSL math on the hex component numbers and renders the result in its P3 space: do the math on the
    // raw components (a plain sRGB UIColor is only a numeric carrier here), then build the result in P3.
    var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
    UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
      .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
    let lightness = brightness * (1 - saturation / 2)
    let hslSaturation = lightness == 0 || lightness == 1 ? 0 : (brightness - lightness) / min(lightness, 1 - lightness)
    let targetLightness: CGFloat = contrast < 1.5 ? 0.88 : 0.8
    let targetSaturation = hslSaturation * (contrast < 1.5 ? 0.75 : 0.85)
    let targetBrightness = targetLightness + targetSaturation * min(targetLightness, 1 - targetLightness)
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
    UIColor(hue: hue, saturation: targetBrightness == 0 ? 0 : 2 * (1 - targetLightness / targetBrightness), brightness: targetBrightness, alpha: 1)
      .getRed(&r, green: &g, blue: &b, alpha: &alpha)
    return Color(.displayP3, red: r, green: g, blue: b)
  }

  private var swapHeader: some View {
      HStack {
        Button { showingWallets = true } label: {
          ZStack {
            if let url = app.account?.avatarURL {
              AccountAvatarImage(url: url) { RColor.Legacy.skeleton }
                .clipShape(Circle())
            } else {
              Circle().fill(app.account?.accentColor ?? RColor.label)
              Text((app.account?.emoji ?? "").uppercased()).font(.system(size: 20))
            }
          }.frame(width: 36, height: 36)
        }.buttonStyle(.pressAnimation())
        Spacer()
        RText(L.t(isBridging ? "swap.modal_types.bridge" : "swap.modal_types.swap"), .title20, weight: .heavy)
        Spacer()
        if degenFeature || remoteConfig.bool("degen_mode") {
          Button {
            reviewing = false
            showingSettings.toggle()
          } label: {
            RText("􀜊", RainbowType(size: 17, lineHeight: 20, tracking: 0, weight: .regular), token: .labelSecondary)
              .frame(width: 34, height: 34)
              .rainbowBackground(.fillSecondary, in: Circle())
              .frame(width: 44, height: 44)
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.8))
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(L.t("expanded_state.swap_details_v2.settings"))
          .accessibilityIdentifier("swap-settings-button")
        } else {
          Color.clear.frame(width: 36, height: 36)
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, (UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
        .first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0) + 2)
  }

  private var flipButton: some View {
      Button {
        let output: Decimal? = quote.flatMap { q in buy.map { AmountFormatting.decimalAmount(raw: q.buyAmount, decimals: $0.decimals) } }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
          let previous = sell
          sell = buy
          buy = previous
          amount = output.map(AmountFormatting.plainString) ?? amount
          amountFromSlider = false
          nativeAmount = ""
          entryMethod = .inputAmount
          focusedEntry = .inputAmount
          outputAmount = ""
          outputNativeAmount = ""
          flipRotation += 180
        }
        nativeGasReserve = nil
        nativeGasFeeRange = nil
        gasLimit = nil
      } label: {
        RText("􀆈", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), color: RColor.labelTertiary.opacity(colorScheme == .dark ? 0.6 : 0.8))
          .rotationEffect(.degrees(flipRotation))
          .frame(width: 30, height: 30)
          .background { RainbowBlurView(style: colorScheme == .dark ? .regular : .light, intensity: 10).clipShape(Circle()) }
          .overlay(Circle().stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0xFFFFFF).opacity(colorScheme == .dark ? 0.03 : 0.5), lineWidth: 4.0 / 3.0))
          .overlay { flipSpinner }
          .animation(.easeInOut(duration: 0.3), value: quoteFetchID != nil)
      }.buttonStyle(.pressAnimation())
      .frame(height: 12)
      .zIndex(1)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Flip assets")
      .accessibilityIdentifier("flip-button")
  }

  private var warningRow: some View {
      HStack {
        if let warning = swapWarning {
          VStack(alignment: degenMode ? .leading : .center, spacing: 12) {
            RText("􀇿 " + warning.title, .sub15, weight: .heavy, color: warning.color)
            if !warning.subtitle.isEmpty {
              RText(warning.subtitle, .caption13, weight: .bold, token: .labelQuaternary)
            }
          }
        } else if let sell, let buy, let inputPrice = inputNativePrice, let outputPrice = outputNativePrice,
           inputPrice > 0, outputPrice > 0 {
          let sameAssetAcrossChains = isBridging
          let index = sameAssetAcrossChains ? 2 : rateIndex
          let from = index == 1 || index == 3 ? buy : sell
          let to = index == 1 ? sell : buy
          let value = index == 0 || index == 1
            ? "\(exchangeRate(inputPrice / outputPrice, nativePrice: index == 0 ? outputPrice : inputPrice, assetType: to.walletAsset?.type)) \(to.symbol)"
            : AmountFormatting.nativeDisplay(index == 2 ? inputPrice : outputPrice)
          exchangeRateBubble(from: "1 \(from.symbol)", to: value, sameAssetAcrossChains: sameAssetAcrossChains)
        }
        Spacer()
        if degenMode {
          Button { reviewing = true } label: {
            HStack(spacing: 4) {
              RText("􀕹", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), token: .labelQuaternary)
              RText(L.t("swap.actions.review"), .caption13, weight: .heavy, token: .labelQuaternary)
            }
            .rainbowForeground(.labelQuaternary)
            .padding(.horizontal, 10).frame(height: 30)
            .overlay(Capsule().stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03), lineWidth: 4.0 / 3.0))
          }
          .buttonStyle(.pressAnimation(scaleTo: 0.9))
          .disabled(!quoteIsCurrent || !hasEnoughBalance || app.account?.isReadOnly != false)
          .opacity(!quoteIsCurrent || !hasEnoughBalance ? 0.4 : 1)
        }
      }.padding(.horizontal, 24).frame(height: 30)
  }

  private var amountSlider: some View {
      SwapAmountSlider(
        fraction: maxSwappable.flatMap { $0 > 0 ? min(1, max(0, NSDecimalNumber(decimal: (sellAmount ?? 0) / $0).doubleValue)) : nil } ?? 0,
        hasBalance: (maxSwappable ?? 0) > 0,
        isBridging: isBridging,
        icon: sell?.icon,
        symbol: sell?.symbol ?? "",
        quoteUpdatedAt: quote == nil ? nil : quoteUpdatedAt,
        assetColor: sellColor,
        staleOutput: (entryMethod == .outputAmount || entryMethod == .outputNative) && !quoteIsCurrent,
        onDraggingChanged: { sliderDragging = $0 }
      ) { fraction in
        guard let balance = maxSwappable, balance > 0 else { return }
        var raw = balance * Decimal(fraction)
        var rounded = Decimal()
        if [0.25, 0.5, 0.75].contains(fraction), raw > 0 {
          let exactIncrement = NSDecimalNumber(decimal: balance).doubleValue / 100
          let base = pow(10.0, floor(log10(exactIncrement)))
          let increment = [10.0, 2.0, 1.0].first { base * $0 <= exactIncrement }! * base
          let incrementDecimals = max(0, -Int(floor(log10(increment))))
          let order = Int(floor(log10(NSDecimalNumber(decimal: raw).doubleValue)))
          let price = NSDecimalNumber(decimal: sell?.priceUSD ?? 0).doubleValue
          let centDecimals = price > 0 ? max(0, Int((log10(price / 0.01)).rounded())) : 6
          let significant = max(0, 1 - order)
          let places = order < 1 ? max(2, centDecimals, significant + 1, incrementDecimals + 1) : max(order > 2 ? 0 : 2, centDecimals - order, incrementDecimals + 1)
          NSDecimalRound(&rounded, &raw, min(20, places), .up)
        } else {
          NSDecimalRound(&rounded, &raw, sell?.decimals ?? 18, .down)
        }
        amount = AmountFormatting.plainString(rounded)
        sliderDerivedAmount = amount
        amountFromSlider = true
        sliderFraction = fraction
        focusedEntry = .inputAmount
        entryMethod = .inputAmount
      }
      .padding(.bottom, -20)
      .offset(y: 14)
  }

  @ViewBuilder
  private var bottomBar: some View {
      if let transactionHash {
        RText("Transaction submitted", .sub15, color: RColor.positive)
        RText(transactionHash, .caption13, token: .labelSecondary, numberOfLines: 1).padding(.horizontal, 20)
      } else {
        if degenMode && quote != nil && hasEnoughBalance && app.account?.isReadOnly == false {
          if executing {
            ProgressView().frame(height: 48)
          } else {
            HStack(spacing: 12) {
              bottomGasControl
              Rectangle().fill(RColor.separatorTertiary).frame(width: 1, height: 32)
              SwapHoldButton(isBridge: isBridging, disabled: !quoteIsCurrent, color: buyColor, textColor: buyActionTextColor,
                showsRewards: rewardsVisible, onRewardsInfo: { showingRewardsEstimate = true }, onPressingChanged: { holdingSwap = $0 }) {
                if let quote { Task { await execute(quote) } }
              }
            }.padding(.horizontal, 20)
          }
        } else {
          HStack(spacing: 12) {
            bottomGasControl
            Rectangle().fill(RColor.separatorTertiary).frame(width: 1, height: 32)
            Button { reviewing = true } label: { reviewButtonLabel }
            .buttonStyle(.pressAnimation(scaleTo: 0.9))
            .disabled(!canOpenReview)
            .opacity(canOpenReview ? 1 : 0.6)
            .accessibilityIdentifier("swap-bottom-action-button")
          }
          .padding(.horizontal, 20)
        }
      }
  }

  private var topPanels: some View {
      VStack(spacing: 0) {
      if searchingSell == true {
        tokenSearch(isSell: true)
      } else if !searchFocused {
        assetPanel(sell, isSell: true).padding(.top, 10)
          .matchedGeometryEffect(id: sell?.id ?? "sell", in: panelNamespace)
      }
      if searchingSell != true && !searchFocused {
      flipButton
      }
      if searchingSell == false {
        tokenSearch(isSell: false)
      } else if !searchFocused {
        assetPanel(buy, isSell: false)
          .matchedGeometryEffect(id: buy?.id ?? "buy", in: panelNamespace)
      }
      }
  }

  private var swapContent: some View {
    VStack(spacing: 12) {
      if !searchFocused {
      swapHeader
      }
      if searchingSell != nil || !searchFocused {
      topPanels
      }
      if searchFocused { Spacer(minLength: 0) }
      if searchingSell == nil && !showingSettings && !reviewing {
        mainControls
      }
      if showingSettings || reviewing { Spacer(minLength: 0) }
    }
  }

  @ViewBuilder private var mainControls: some View {
    warningRow
    Spacer(minLength: 0)
    amountSlider
    if let error { RText(error, .caption13, color: RColor.negative).padding(.horizontal, 20) }
    numberPad
    Spacer().frame(height: 24)
    bottomBar
    activationCallout
    Spacer().frame(height: 22)
  }

  private var presentedContent: some View {
    swapContent
    .padding(.vertical, 12)
    // SwapBackground.tsx:18-30,52-54 and swaps.ts:124-131 (test mode uses the input color).
    .background {
      if colorScheme == .dark {
        Color.black.overlay(sellColor.opacity(0.1118034)).ignoresSafeArea()
      } else {
        Color.white.overlay(sellColor.opacity(0.06)).ignoresSafeArea()
      }
    }
    .overlay(alignment: .top) {
      if !searchFocused {
        Capsule().fill(RColor.secondary60.opacity(0.55)).frame(width: 36, height: 5)
          .padding(.top, (UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0) + 6)
          .allowsHitTesting(false)
      }
    }
    .overlay(alignment: .bottom) {
      if editingGas {
        gasPanel.padding(.horizontal, 12).padding(.bottom, 34)
          .offset(y: panelDragOffset).simultaneousGesture(panelDismissGesture)
      } else if showingSettings {
        settings.padding(.horizontal, 12).padding(.bottom, 34)
          .offset(y: panelDragOffset).simultaneousGesture(panelDismissGesture)
      } else if reviewing {
        review.padding(.horizontal, 12).padding(.bottom, 34)
          .offset(y: panelDragOffset).simultaneousGesture(panelDismissGesture)
      }
    }
    .onChange(of: panelDragActive) { _, active in
      if !active { panelDragStart = nil }
    }
    .overlay {
      if choosingPreferredNetwork {
        ZStack(alignment: .bottom) {
          Color.black.opacity(0.75).ignoresSafeArea().onTapGesture { choosingPreferredNetwork = false }
          NetworkSelector(
            selected: Binding(get: { preferredNetwork == 0 ? nil : preferredNetwork }, set: { preferredNetwork = $0 ?? 0 }),
            onSelect: { _ in choosingPreferredNetwork = false },
            preferredNetworks: networks
          )
          .padding(.horizontal, 8)
          .padding(.bottom, (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0) + 5)
        }.ignoresSafeArea()
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous))
    .background(Color.black.ignoresSafeArea())
    // navigation/config.tsx:63-91,252-263: the full-screen swap route allows drag-to-dismiss.
    .offset(y: dismissDragOffset)
    .simultaneousGesture(
      DragGesture(minimumDistance: 12)
        .updating($dismissDragOffset) { value, offset, transaction in
          guard !editingGas, !showingSettings, !reviewing, !holdingSwap, !sliderDragging,
                value.translation.height > 0,
                value.translation.height > abs(value.translation.width) else { return }
          transaction.animation = nil
          offset = value.translation.height
        }
        .onEnded { value in
          guard !editingGas, !showingSettings, !reviewing, !holdingSwap, !sliderDragging,
                value.translation.height > abs(value.translation.width) else { return }
          if value.translation.height > 60 || value.predictedEndTranslation.height > 200 { dismiss() }
        }
    )
  }

  private var lifecycleContent: some View {
    presentedContent
    .task(id: "\(buy?.id ?? "")|\(colorScheme)") {
      extractedBuyColor = nil
      guard let asset = buy?.walletAsset, asset.primaryColor == nil else { return }
      let color = await AssetColor.color(for: asset, isDark: colorScheme == .dark)
      if !Task.isCancelled { extractedBuyColor = color }
    }
    .task(id: atomicKey) {
      atomicReview = nil
      atomicReviewKey = nil
      let key = atomicKey
      guard DelegationStatusClient.enabled(remoteConfig: remoteConfig),
            let quote, let account = app.account, !account.isReadOnly, account.ledgerDeviceID == nil,
            let network = TransferNetwork.broadcasting(chainId: quote.chainId) else { return }
      let service = DelegationExecutionService(remoteConfig: remoteConfig)
      do {
        let calls = try await SwapAtomicCalls.prepare(quote, owner: account.address, network: network)
        let sponsor = remoteConfig.bool("sponsored_swaps_enabled")
          && (networks.first { $0.id == quote.chainId }?.sponsorshipEligible ?? (quote.chainId != 1))
        let prepared = try await service.prepareCalls(account: account, chainId: quote.chainId, calls: calls, sponsor: sponsor)
        guard !Task.isCancelled, atomicKey == key else { return }
        atomicReview = prepared
        atomicReviewKey = prepared == nil ? nil : key
      } catch is CancellationError {
        return
      } catch {
        if !Task.isCancelled { Log.warn("[swap] atomic preparation unavailable: \(error.localizedDescription)") }
      }
    }
    .task(id: "\(app.account?.id.uuidString ?? "")|\(sell?.chainId ?? 0)") {
      guard let account = app.account, let chainId = sell?.chainId else { willDelegate = false; return }
      let result = await DelegationExecutionService(remoteConfig: remoteConfig).willDelegate(account: account, chainId: chainId)
      if !Task.isCancelled { willDelegate = result }
    }
    .task { await FavoritesStore.shared.loadDefaults() }
    .task { if let loaded = try? await BackendNetworksClient().fetchNetworks() { networks = loaded } }
    .task(id: sell?.chainId ?? (preferredNetwork == 0 ? 1 : preferredNetwork)) {
      await SwapVerifiedTokens.shared.refresh(chainId: sell?.chainId ?? (preferredNetwork == 0 ? 1 : preferredNetwork))
    }
  }

  var body: some View {
    lifecycleContent
    .onChange(of: sell?.chainId) { oldChain, newChain in
      guard initialized, oldChain != newChain else { return }
      if slippageTenths == defaultSlippageTenths(for: oldChain ?? 1) {
        slippageTenths = defaultSlippageTenths(for: newChain ?? 1)
      }
    }
    .onChange(of: quoteInputsID) { _, _ in quoteRequestID = "" }
    .task(id: requestID) { await refreshQuote() }
    .task(id: quoteUpdatedAt) { await updateQuoteGasLimit() }
    .task(id: rewardsTaskID) { await loadRewardsEstimate() }
    .task(id: sell?.chainId) { await loadGasSuggestions() }
    .task(id: reserveInputsID) { updateNativeGasReserve() }
    .task(id: app.userAssets?.count) { initializeFromAssets() }
    .task(id: "\(sell?.id ?? "")|\(currencyCode)") { await loadInputNativePrice() }
    .task(id: "\(buy?.id ?? "")|\(currencyCode)") { await loadOutputNativePrice() }
    .onChange(of: outputQuotesDisabled) { _, disabled in
      if disabled && (focusedEntry == .outputAmount || focusedEntry == .outputNative) {
        focusedEntry = .inputAmount
        entryMethod = .inputAmount
      }
    }
    .explainSheet(item: $explain)
    .sheet(isPresented: $showingRewardsEstimate) { RewardsEstimateSheet(estimatedAmount: rewardsAmount) }
    .sheet(isPresented: $showingWallets) { ChangeWalletSheet() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("swap-screen")
  }

  /// Initial input/output selection once the user's assets are known (swap-provider.tsx initial state).
  private func initializeFromAssets() {
    guard !initialized, let assets = app.userAssets else { return }
    let initial = self.prefill ?? router.swapPrefill
    let preferredNative: WalletAsset? = assets.filter { $0.isNativeAsset && $0.chainId == preferredNetwork }.max { $0.nativeValue < $1.nativeValue }
    let native: WalletAsset? = assets.filter(\.isNativeAsset).max { $0.nativeValue < $1.nativeValue }
    let preferred: WalletAsset? = assets.filter { $0.chainId == preferredNetwork }.max { $0.nativeValue < $1.nativeValue }
    let fallback: WalletAsset? = assets.max { $0.nativeValue < $1.nativeValue }
    let prefilled: WalletAsset? = initial?.inputAsset
    let candidates: [WalletAsset?] = [prefilled, preferredNative, native, preferred, fallback]
    let asset = candidates.lazy.compactMap { $0 }.first
    slippageTenths = defaultSlippageTenths(for: asset?.chainId ?? 1)
    if let asset {
      sell = SwapAsset(asset)
      amount = AmountFormatting.plainString(asset.amount / 2)
      sliderDerivedAmount = amount
      amountFromSlider = true
    }
    let output: SwapAsset? = initial?.outputAsset.map(SwapAsset.init)
    buy = output
    if output == nil { searchingSell = false } else { searchingSell = sell == nil ? true : nil }
    initialized = true
    router.clearSwapPrefill()
  }

  private func defaultSlippageTenths(for chainId: Int) -> Int {
    if AppEnvironment.isTest { return 1000 }
    let configured = (remoteConfig.value("default_slippage_bips_chainId") as? [String: Any])?[String(chainId)] as? Int
    let fallback = chainId == 1 ? 100 : [56, 137].contains(chainId) ? 200 : 500
    let bips = (configured ?? 0) > 0 ? configured! : fallback
    return (bips + 5) / 10
  }

  private func updateQuoteGasLimit() async {
    guard let quote, let owner = app.account?.address,
          let network = TransferNetwork.broadcasting(chainId: quote.chainId) else { return }
    do {
      let call = try SwapSigner.prepare(quote)
      let limit = try await SwapSigner.estimateGasLimit(quote, call: call, owner: owner, network: network, networks: networks)
      try Task.checkCancellation()
      gasLimit = limit
    } catch {}
  }

  private func tokenSearch(isSell: Bool) -> some View {
    SwapTokenList(side: isSell ? .sell : .buy, inputAsset: sell?.walletAsset, selectedColor: isSell ? sellColor : (buy == nil ? .blue50 : buyColor), onFocusChange: { searchFocused = $0 }, onCancel: {
      withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = nil }
    }) { selected in
      searchFocused = false
      let asset = SwapAsset(selected)
      if isSell {
        if sell?.id != asset.id { amountFromSlider = false; sliderDerivedAmount = nil }
        sell = asset
        nativeGasReserve = nil
        nativeGasFeeRange = nil
        gasLimit = nil
        if entryMethod == .inputNative && (asset.priceUSD ?? 0) <= 0 { entryMethod = .inputAmount; focusedEntry = .inputAmount }
      } else {
        buy = asset
        if entryMethod == .outputNative && (asset.priceUSD ?? 0) <= 0 { entryMethod = .outputAmount; focusedEntry = .outputAmount }
      }
      withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = nil }
    }
    .frame(height: searchFocused ? UIScreen.main.bounds.height - (UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0)
      - 20 - swapKeyboardHeight : nil)
    .frame(maxHeight: searchFocused ? nil : .infinity)
    .background(colorScheme == .dark ? (isSell ? sellColor : buyColor).opacity(0.08) : Color.white.opacity(0.8),
                in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous)
      .stroke(colorScheme == .dark ? (isSell ? sellColor : buyColor).opacity(0.1) : Color.white, lineWidth: 4.0 / 3.0))
    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    .padding(.top, searchFocused ? max(0, (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0) - 12) : 0)
    .padding(.horizontal, 12)
    .transition(.opacity)
  }

  // ExchangeRateBubble.tsx:96-130; decimalFormatter.ts:35-92.
  private func exchangeRate(_ amount: Decimal, nativePrice: Decimal, assetType: String?) -> String {
    let number = NSDecimalNumber(decimal: amount).doubleValue
    let order = Int(floor(log10(number)))
    let price = NSDecimalNumber(decimal: nativePrice).doubleValue
    let cents = Int(round(max(0, log10(price / 0.01))))
    let fraction = AmountFormatting.plainString(amount).split(separator: ".", omittingEmptySubsequences: false).dropFirst().first ?? ""
    let significant = fraction.firstIndex(where: { $0 != "0" }).map { fraction.distance(from: fraction.startIndex, to: $0) + 1 } ?? 0
    let stableMinimum = assetType == "stablecoin" ? 2 : 0
    let minimum = order < 1 ? max(stableMinimum, significant) : stableMinimum
    let maximum = order < 1 ? max(2, cents, significant + 1) : max(order > 2 ? 0 : 2, cents - order)
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.roundingMode = .ceiling
    formatter.minimumFractionDigits = min(20, minimum)
    formatter.maximumFractionDigits = min(20, max(minimum, maximum - 1))
    return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? AmountFormatting.plainString(amount)
  }

  private func exchangeRateBubble(from: String, to: String, sameAssetAcrossChains: Bool) -> some View {
    Button {
      rateIndex = sameAssetAcrossChains ? 2 : (rateIndex + 1) % 4
    } label: {
      HStack(spacing: 6) {
        RText(from, .caption13, weight: .heavy, token: .labelQuaternary)
        RText("􀄭", RainbowType(size: 10, lineHeight: 12, tracking: 0, weight: .heavy), token: .labelQuaternary)
          .frame(width: 20, height: 20)
          .background(Color(uiColor: UIColor(RColor.fillTertiary).withAlphaComponent(0.04)), in: Circle())
        RText(to, .caption13, weight: .heavy, token: .labelQuaternary)
      }
      .opacity(colorScheme == .dark ? 0.6 : 0.75)
      .padding(.horizontal, 10).frame(height: 30)
      .overlay(Capsule().stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03), lineWidth: 4.0 / 3.0))
      .padding(.horizontal, 24)
      .padding(.vertical, 12)
      .contentShape(Rectangle())
      .padding(.horizontal, -24)
      .padding(.vertical, -12)
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(from) \u{10012D} \(to)")
    .accessibilityIdentifier("swap-exchange-rate-bubble")
  }

  private var swapKeyboardHeight: CGFloat {
    switch UIScreen.main.bounds.height {
    case 568, 667: 216
    case 736: 226
    case 812, 844, 852, 874: 291
    case 896: 301
    case 956: 318
    default: floor(UIScreen.main.bounds.height / 3)
    }
  }

  private func assetPanel(_ asset: SwapAsset?, isSell: Bool) -> some View {
    VStack(spacing: 16) {
      HStack(spacing: 10) {
        if let asset {
          RainbowCoinIcon(icon: asset.icon, symbol: asset.symbol, size: 36)
            .overlay(alignment: .bottomLeading) {
              if asset.chainId != 1,
                 let url = asset.walletAsset?.chainBadgeURL ?? networks.first(where: { $0.id == asset.chainId })?.icons?.badgeURL.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                  .frame(width: 25.6, height: 25.6)
                  .offset(x: -4.8, y: -3.2)
                  .frame(width: 16, height: 16, alignment: .topLeading)
                  .clipShape(Circle())
                  .offset(x: -8)
              }
            }
        }
        else { Circle().rainbowForeground(colorScheme == .dark ? .fillQuaternary : .fillTertiary).frame(width: 36, height: 36) }
        Button {
          if isSell { focusedEntry = .inputAmount } else { focusOutput(.outputAmount) }
        } label: {
          let displayed: String = isSell
            ? formattedSellAmount
            : (entryMethod == .outputAmount ? outputAmount : quotedOutput.map { SwapAmountFormatter.quote($0, nativePrice: outputNativePrice, assetType: asset?.walletAsset?.type) } ?? "")
          HStack(spacing: 0) {
            RText(displayed.isEmpty ? "0" : displayed, .heading30, weight: .bold,
                  color: displayed.isEmpty || displayed == "0" ? Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x1B1D1F).opacity(0.2) : (isSell ? sellAmountColor : buyAmountColor),
                  numberOfLines: 1)
              .overlay(alignment: .leading) {
                if (displayed.isEmpty || displayed == "0") && focusedEntry == (isSell ? .inputAmount : .outputAmount) && !sliderDragging {
                  SwapCaret(color: isSell ? sellAmountColor : buyAmountColor, native: false).id(displayed)
                }
              }
            if !displayed.isEmpty && displayed != "0" && focusedEntry == (isSell ? .inputAmount : .outputAmount) && !sliderDragging {
              SwapCaret(color: isSell ? sellAmountColor : buyAmountColor, native: false).id(displayed)
            }
            Spacer(minLength: 0)
          }
        }.buttonStyle(.plain)
        .contextMenu {
          Button(L.t("copy")) { UIPasteboard.general.string = displayedAmount(isSell: isSell) }
          if isSell || !outputQuotesDisabled {
            Button(L.t("paste")) { pasteAmount(UIPasteboard.general.string, isSell: isSell) }
          }
        }
        Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = isSell } } label: {
          HStack(spacing: 5) {
            RText(asset?.symbol ?? L.t("swap.select"), .body17, weight: .heavy, color: asset == nil ? .white : (isSell ? .white : buyActionTextColor))
            RText("􀆏", RainbowType(size: 15, lineHeight: 18, tracking: 0, weight: .bold), color: asset == nil ? .white : (isSell ? .white : buyActionTextColor)).opacity(colorScheme == .dark ? 0.76 : 0.8)
          }
          .foregroundStyle(asset == nil ? Color.white : (isSell ? Color.white : buyActionTextColor))
          .padding(.leading, 14).padding(.trailing, 10).frame(height: 36)
          .background(isSell ? sellColor : buyColor, in: RoundedRectangle(cornerRadius: 24))
          .shadow(color: (isSell ? sellColor : buyColor).opacity(colorScheme == .dark ? 0 : 0.2), radius: 9, y: 6)
        }.buttonStyle(.pressAnimation())
      }
      HStack {
        let value = isSell ? sellAmount : quotedOutput
        let nativeEntry: SwapEntry = isSell ? .inputNative : .outputNative
        let nativeText = isSell ? nativeAmount : outputNativeAmount
        Button { if isSell { focusedEntry = nativeEntry } else { focusOutput(nativeEntry) } } label: {
          let rawNative = nativeText.isEmpty ? "0" : nativeText
          let display = entryMethod == nativeEntry
            ? (selectedCurrency.code == "RUB" ? rawNative + selectedCurrency.symbol : selectedCurrency.symbol + rawNative)
            : AmountFormatting.nativeDisplay((value ?? 0) * ((isSell ? inputNativePrice : outputNativePrice) ?? 0), currency: selectedCurrency)
          HStack(spacing: 0) {
            RText(display, .body17, weight: .heavy, color: (value ?? 0) == 0 ? Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x1B1D1F).opacity(0.2) : RColor.labelTertiary)
            if focusedEntry == nativeEntry && !sliderDragging {
              SwapCaret(color: isSell ? sellAmountColor : buyAmountColor, native: true).id(display)
            }
          }
        }
        .buttonStyle(.plain)
        .disabled(((isSell ? inputNativePrice : outputNativePrice) ?? 0) <= 0 && (isSell || !outputQuotesDisabled))
        Spacer()
        let balanceLabel = asset.map { ($0.balance ?? 0) > 0 ? AmountFormatting.balanceDisplay($0.balance ?? 0, decimals: $0.decimals, symbol: $0.symbol) : L.t("swap.no_balance") } ?? (isSell ? L.t("swap.token_to_swap") : L.t("swap.token_to_get"))
        Button {
          guard isSell, let maximum = maxSwappable else { return }
          amount = AmountFormatting.plainString(maximum)
          amountFromSlider = true
          sliderDerivedAmount = amount
          sliderFraction = 1
          focusedEntry = .inputAmount
          entryMethod = .inputAmount
        } label: {
          RText(balanceLabel, .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
            .opacity((asset?.balance ?? 0) > 0 ? 1 : (colorScheme == .dark ? 0.6 : 0.75))
            .padding(.horizontal, 5).frame(height: 20)
            .overlay(RoundedRectangle(cornerRadius: 8.5).stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03), lineWidth: 4.0 / 3.0))
        }.buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 20).frame(height: 104)
    // useSwapInputStyles.ts:34-56: high-contrast asset color at 8% with a 6% stroke.
    .background(colorScheme == .dark ? (isSell ? sellColor : buyColor).opacity(0.08) : Color.white.opacity(0.8),
                in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous)
      .stroke(colorScheme == .dark ? (isSell ? (sell == nil ? Color(hex: 0x9CA4AD) : sellAmountColor) : (buy == nil ? Color(hex: 0x9CA4AD) : buyAmountColor)).opacity(0.06) : Color.white, lineWidth: 4.0 / 3.0))
    .padding(.horizontal, 12)
  }

  // useSwapTextStyles.ts:90-98: ETH's dark accent differs from its surface color.
  private var sellAmountColor: Color {
    sell?.walletAsset?.isNativeAsset == true && sell?.symbol == "ETH" && colorScheme == .dark
      ? Color(hex: 0x9CA4AD) : sellColor
  }
  private var buyAmountColor: Color {
    buy?.walletAsset?.isNativeAsset == true && buy?.symbol == "ETH" && colorScheme == .dark
      ? Color(hex: 0x9CA4AD) : buyColor
  }

  // swaps.ts:107-114: choose dark text when the asset color has insufficient white contrast.
  private var buyActionTextColor: Color {
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    guard UIColor(buyColor).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return .white }
    func linear(_ component: CGFloat) -> CGFloat {
      component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
    }
    let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    return 1.05 / (luminance + 0.05) < (colorScheme == .dark ? 2.6 : 2) ? .black : .white
  }


  // SettingsPanel.tsx:69–120; useSwapSettings.ts:17–42.
  private var settings: some View {
    VStack(spacing: 0) {
      RText(L.t("expanded_state.swap_details_v2.settings"), .title20, weight: .heavy)
        .padding(.bottom, 28)
      Button {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { degenMode.toggle() }
      } label: {
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 12) {
            RText(L.t("expanded_state.swap_details_v2.degen_mode"), .body17, weight: .heavy)
            RText(L.t("expanded_state.swap_details_v2.degen_mode_description"), .caption13, weight: .bold, token: .labelTertiary)
          }
          Spacer(minLength: 8)
          ZStack(alignment: .leading) {
            Capsule().fill(degenMode ? Color.green60.opacity(0.72) : Color(uiColor: UIColor(RColor.fillSecondary).withAlphaComponent(0.12)))
              .overlay(Capsule().stroke(Color(uiColor: UIColor(RColor.separatorSecondary).withAlphaComponent(0.06)), lineWidth: 1))
            Circle().fill(Color.white).frame(width: 16, height: 16).offset(x: degenMode ? 12 : 2)
          }
          .frame(width: 30, height: 20).offset(y: -4)
          .accessibilityHidden(true)
        }
        .padding(.leading, 20).padding(.trailing, 16).padding(.vertical, 20)
        .rainbowBackground(colorScheme == .dark ? .fillQuaternary : .fillTertiary, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(RColor.separatorSecondary, lineWidth: 1))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(L.t("expanded_state.swap_details_v2.degen_mode"))
      .accessibilityValue(degenMode ? "On" : "Off")
      .accessibilityIdentifier("swap-settings-panel-degen-mode-button")
      .padding(.bottom, 28)
      if degenMode && sell != nil && buy != nil {
        SwapSlippageRow(slippageTenths: $slippageTenths)
          .padding(.horizontal, 12)
        Rectangle().fill(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03)).frame(height: 4.0 / 3.0)
          .padding(.horizontal, 12).padding(.vertical, 28)
      }
      VStack(spacing: 28) {
        HStack(spacing: 12) {
          RText("􀤆", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), token: .labelTertiary).frame(width: 16, height: 9)
          RText(L.t("expanded_state.swap_details_v2.preferred_network"), .sub15, weight: .semibold, token: .labelTertiary)
          Spacer()
          Button { choosingPreferredNetwork = true } label: {
            HStack(spacing: 6) {
              if let network = networks.first(where: { $0.id == preferredNetwork }),
                 let url = network.icons?.badgeURL.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                  .frame(width: 25.6, height: 25.6).offset(y: 1.6)
                  .frame(width: 16, height: 16).clipShape(Circle())
              } else if preferredNetwork == 0 {
                RText("􀒙", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), token: .labelSecondary)
              }
              RText(networks.first(where: { $0.id == preferredNetwork })?.label ?? L.t("expanded_state.swap_details_v2.automatic"),
                    .sub15, weight: .heavy)
              RText("􀆏", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), token: .labelSecondary)
            }
          }
          .buttonStyle(.pressAnimation())
          .accessibilityIdentifier("network-selector-button")
        }
        Rectangle().fill(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03)).frame(height: 4.0 / 3.0)
      }.padding(.horizontal, 12)
      Spacer(minLength: 0)
      Button { showingSettings = false } label: {
        RText(L.t("button.done"), .body17, weight: .heavy, color: buyActionTextColor)
          .frame(maxWidth: .infinity).frame(height: 48)
          .background(buyColor, in: Capsule())
      }
      .accessibilityIdentifier("swap-bottom-action-button")
    }
    // useAnimatedSwapStyles.ts:186-230; constants.ts:22-27.
    .padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 16)
    .frame(height: degenMode && sell != nil && buy != nil ? 366 : 299)
    .background {
      RoundedRectangle(cornerRadius: 40, style: .continuous)
        .fill(buyColor.opacity(0.06))
    }
    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(buyColor.opacity(0.2), lineWidth: 4.0 / 3.0))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("swap-settings-panel")
  }

  private func openGasPanel() {
    draftGasSpeed = gasSpeed
    draftCustomFee = customFee
    draftLegacyGasPrice = legacyGasPrice
    gasPanelEdited = false
    editingGas = true
  }

  private func closeGasPanel() {
    if gasPanelEdited {
      if let chainId = sell?.chainId {
        setGasSettings(SwapGasSettings(
          speed: .custom, customFee: draftCustomFee, legacyGasPrice: draftLegacyGasPrice), for: chainId)
      }
    }
    editingGas = false
  }

  private var panelDismissGesture: some Gesture {
    DragGesture(minimumDistance: 12)
      .updating($panelDragOffset) { value, offset, transaction in
        guard (editingGas || showingSettings || reviewing), !holdingSwap else { return }
        transaction.animation = nil
        let y = value.translation.height - (panelDragStart ?? value.translation.height)
        let upward = max(-200, min(0, y))
        offset = max(0, y) + upward / (1 - upward * 9 / 200)
      }
      .updating($panelDragActive) { _, active, _ in active = true }
      .onChanged { value in
        guard (editingGas || showingSettings || reviewing), !holdingSwap else { return }
        if panelDragStart == nil { panelDragStart = value.translation.height }
      }
      .onEnded { value in
        defer { panelDragStart = nil }
        guard !holdingSwap, let panelDragStart,
              (value.velocity.height >= 0 && value.translation.height - panelDragStart > 80) || value.velocity.height > 500 else { return }
        if editingGas { closeGasPanel() }
        else if showingSettings { showingSettings = false }
        else if reviewing { reviewing = false }
      }
  }

  @ViewBuilder private var gasPanel: some View {
    if let gasSuggestions {
      VStack(spacing: 0) {
        SwapGasPanel(suggestions: gasSuggestions, speed: $draftGasSpeed,
          customFee: Binding(get: { draftCustomFee }, set: { draftCustomFee = $0; gasPanelEdited = true }),
          legacyGasPrice: Binding(get: { draftLegacyGasPrice }, set: { draftLegacyGasPrice = $0; gasPanelEdited = true }),
          gasLimit: gasLimit, ethPrice: app.nativeAssetPrice(chainId: sell?.chainId ?? 1),
          isEIP1559: gasSuggestions.isEIP1559, supportsPriorityFee: gasSuggestions.supportsPriorityFee)
        Button {
          closeGasPanel()
        } label: {
          RText(L.t("button.done"), .body17, weight: .heavy, color: buyActionTextColor)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(buyColor, in: Capsule())
        }
        .accessibilityIdentifier("swap-bottom-action-button")
      }
      .padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 16)
      .background(RoundedRectangle(cornerRadius: 40, style: .continuous).fill(buyColor.opacity(0.06)))
      .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(buyColor.opacity(0.2), lineWidth: 4.0 / 3.0))
      .accessibilityIdentifier("gas-panel")
    }
  }


  private var review: some View {
    VStack(spacing: 0) {
      if let buy, let sell, let quote {
        let outputDriven = entryMethod == .outputAmount || entryMethod == .outputNative
        let minimum = quote.buyAmountDisplayMinimum ?? quote.buyAmountMinusFees
        let maximum = quote.sellAmountDisplay ?? quote.sellAmountMinusFees
        let value = outputDriven
          ? maximum.map { AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: $0, decimals: sell.decimals), decimals: sell.decimals, symbol: sell.symbol) } ?? L.t("swap.unknown")
          : minimum.map { AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: $0, decimals: buy.decimals), decimals: buy.decimals, symbol: buy.symbol) } ?? "–"
        let percent = quote.feePercentageBasisPoints.flatMap { Decimal(string: $0) }.map {
          AmountFormatting.plainString($0 / Decimal(string: "10000000000000000")!) + "%"
        }
        let feeAmount = quote.fee.map {
          AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: $0, decimals: quote.feeTokenAsset?.decimals ?? 18),
                                         decimals: quote.feeTokenAsset?.decimals ?? 18, symbol: quote.feeTokenAsset?.symbol ?? "ETH")
        }
        let network = networks.first { $0.id == sell.chainId }
        SwapReviewPanel(networkName: network?.label ?? TransferNetwork.broadcasting(chainId: sell.chainId)?.name ?? "", networkIcon: (network?.icons?.badgeURL ?? network?.nativeAsset?.iconURL).flatMap(URL.init(string:)), minimumOrMaximum: value,
                        isInputBased: !outputDriven, rainbowFeeAmount: feeAmount, rainbowFeePercent: percent,
                        slippageTenths: $slippageTenths,
                        gas: isSponsored ? nil : AnyView(swapGasMenu))
        Spacer(minLength: 0)
        if let error { RText(error, .caption13, color: RColor.negative) }
        if executing { ProgressView() } else {
          SwapHoldButton(isBridge: isBridging, disabled: !hasEnoughBalance || !quoteIsCurrent, color: buyColor, textColor: buyActionTextColor,
            showsRewards: rewardsVisible, onRewardsInfo: { showingRewardsEstimate = true }, onPressingChanged: { holdingSwap = $0 }) {
            Task { await execute(quote) }
          }
        }
        activationCallout
      }
    }
    // useAnimatedSwapStyles.ts:186-230: 412 - row height 10 - row gap 24.
    .padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 16)
    .frame(height: isSponsored ? 310 : 378)
    .background {
      RoundedRectangle(cornerRadius: 40, style: .continuous)
        .fill(buyColor.opacity(0.06))
    }
    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).stroke(buyColor.opacity(0.2), lineWidth: 4.0 / 3.0))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("review-panel")
  }

  // Port of src/__swaps__/screens/Swap/components/GasButton.tsx:188-194.
  @ViewBuilder private var activationCallout: some View {
    if let chainId = sell?.chainId {
      SmartWalletActivationCallout(wallet: app.account, chainId: chainId) { account, chain in
        await DelegationExecutionService(remoteConfig: remoteConfig).willDelegate(account: account, chainId: chain)
      }
    }
  }

  private var selectedGasPrice: Decimal {
    guard let suggestions = gasSuggestions else { return 0 }
    guard gasSpeed == .custom else { return suggestions.estimatedFee(for: gasSpeed) }
    guard suggestions.isEIP1559 else {
      return legacyGasPrice ?? suggestions.estimatedFee(for: .normal)
    }
    let base = customFee?.base ?? suggestions.maxBaseFee(for: .normal)
    let priority = customFee?.priority ?? suggestions.priority(for: .normal)
    return min(base, Decimal(string: suggestions.data.currentBaseFee) ?? 0) + priority
  }

  private var bottomGasControl: some View {
    Menu {
      gasSpeedMenuItems
    } label: {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 4) {
          RText(gasSpeedGlyph(gasSpeed), RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold),
                color: gasSpeed == .fast ? Color.red50 : gasSpeed == .urgent ? Color.yellow60 : gasSpeed == .custom ? RColor.labelSecondary : Color.blue50)
            .frame(width: 18)
          RText(L.t("gas.speeds.\(gasSpeed.rawValue)"), .sub15, weight: .heavy)
          RText("􀆏", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), token: .labelSecondary).frame(width: 12)
        }
        HStack(spacing: 4) {
          RText("􀵟", RainbowType(size: 11, lineHeight: 14, tracking: 0, weight: .heavy), token: .labelQuaternary).frame(width: 18)
          if gasSuggestions != nil, let gasLimit, let chain = sell?.chainId,
             let price = app.nativeAssetPrice(chainId: chain) {
            RText(AmountFormatting.nativeDisplay(selectedGasPrice * Decimal(gasLimit) / pow(10, 18) * Decimal(price)), .sub15, weight: .bold, token: .labelTertiary)
          } else {
            RText("--", .sub15, weight: .bold, token: .labelTertiary)
          }
        }
      }
    }
    .disabled(gasSuggestions == nil)
  }

  private var swapGasMenu: some View {
    HStack {
      Button {
        let network = networks.first { $0.id == sell?.chainId }
        let name = network?.label ?? ""
        let symbol = network?.nativeAsset?.symbol ?? ""
        let icon = network?.nativeAsset?.iconURL.flatMap(URL.init(string:))
        explain = willDelegate ? .smartWalletActivation(network: name, symbol: symbol, icon: icon) : .gas(network: name, symbol: symbol, icon: icon)
      } label: {
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 4) {
            if let network = networks.first(where: { $0.id == sell?.chainId }),
               let url = (network.icons?.badgeURL ?? network.nativeAsset?.iconURL).flatMap(URL.init(string:)) {
              AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                .frame(width: 16, height: 16).clipShape(Circle())
            }
            if let suggestions = gasSuggestions, let gasLimit, let chain = sell?.chainId,
               let price = app.nativeAssetPrice(chainId: chain) {
              RText(AmountFormatting.nativeDisplay(selectedGasPrice * Decimal(gasLimit) / pow(10, 18) * Decimal(price)), .sub15, weight: .heavy)
              if let time = suggestions.estimatedTime(for: gasSpeed, custom: customFee) {
                RText(time, .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
              }
            } else {
              RText("--", .sub15, weight: .heavy)
            }
          }
          HStack(spacing: 4) {
            RText(L.t("gas.network_fee"), .caption13, weight: .bold, token: .labelTertiary)
            RText("􀅴", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .semibold), color: Color(uiColor: UIColor(RColor.labelTertiary).withAlphaComponent(0.24)))
          }
        }
      }.buttonStyle(.plain)
      Spacer()
      HStack(spacing: 8) {
        Menu {
          gasSpeedMenuItems
        } label: {
          HStack(spacing: 5) {
            RText(gasSpeedGlyph(gasSpeed), RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold),
                  color: gasSpeed == .urgent ? Color.yellow60 : gasSpeed == .fast ? Color.red50 : gasSpeed == .custom ? RColor.labelSecondary : Color.blue50)
            RText(L.t("gas.speeds.\(gasSpeed.rawValue)"), .sub15, weight: .heavy)
            RText("􀆏", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .bold), token: .labelSecondary)
          }
          .padding(.horizontal, 8).frame(height: 30)
          .overlay(Capsule().stroke(buyColor, lineWidth: 2))
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.825))
        .disabled(gasSuggestions == nil)
        .accessibilityIdentifier("gas-speed-pager")
        Button { openGasPanel() } label: {
          RText("􀌆", RainbowType(size: 15, lineHeight: 18, tracking: 0, weight: .heavy), token: .label).frame(width: 30, height: 30)
            .overlay(Circle().stroke(RColor.separatorSecondary, lineWidth: 4.0 / 3.0))
        }
        .buttonStyle(.pressAnimation())
        .disabled(gasSuggestions == nil)
        .accessibilityLabel(L.t("expanded_state.swap_details_v2.settings"))
      }
    }
  }

  @ViewBuilder private var gasSpeedMenuItems: some View {
    ForEach([SendGasSpeed.normal, .fast, .urgent, .custom], id: \.self) { speed in
      Button {
        if speed == .custom {
          openGasPanel()
        } else {
          if let chainId = sell?.chainId {
            var settings = gasSettings
            settings.speed = speed
            setGasSettings(settings, for: chainId)
          }
        }
      } label: {
        Label {
          Text(L.t("gas.speeds.\(speed.rawValue)"))
          if let subtitle = gasSpeedSubtitle(speed) { Text(subtitle) }
        } icon: {
          Image(systemName: gasSpeedMenuIcon(speed))
        }
      }
    }
  }

  private func gasSpeedSubtitle(_ speed: SendGasSpeed) -> String? {
    let maximum: Decimal
    let priority: Decimal
    if speed == .custom {
      if let legacyGasPrice {
        return "\(AmountFormatting.plainString(AmountFormatting.round(legacyGasPrice / pow(10, 9), places: 2))) Gwei"
      }
      guard let customFee else { return nil }
      maximum = customFee.base + customFee.priority
      priority = customFee.priority
    } else {
      guard let gasSuggestions else { return nil }
      maximum = gasSuggestions.maxFee(for: speed)
      priority = gasSuggestions.priority(for: speed)
    }
    let high = AmountFormatting.plainString(AmountFormatting.round(maximum / pow(10, 9), places: 2))
    if gasSuggestions?.isEIP1559 == false { return "\(high) Gwei" }
    guard let suggestions = gasSuggestions, let base = Decimal(string: suggestions.data.currentBaseFee) else {
      return "\(high) Gwei"
    }
    let low = AmountFormatting.plainString(AmountFormatting.round((base + priority) / pow(10, 9), places: 2))
    return "\(low) - \(high) Gwei"
  }

  private func gasSpeedMenuIcon(_ speed: SendGasSpeed) -> String {
    switch speed {
    case .urgent: "bolt"
    case .fast: "flame"
    case .normal: "clock"
    case .custom: "gearshape"
    }
  }

  private func gasSpeedGlyph(_ speed: SendGasSpeed) -> String {
    switch speed {
    case .urgent: "􀋦"
    case .fast: "􀙭"
    case .normal: "􀐫"
    case .custom: "􀣌"
    }
  }

  private var numberPad: some View {
    NumberPad(style: .swap) { key in
      switch key {
      case .digit(let value): updateAmount(String(value))
      case .decimal: updateAmount(".")
      case .backspace: updateAmount("delete")
      }
    }
    .offset(y: 12)
  }

  // SyncSwapStateAndSharedValues.tsx:180–234, 239–289.
  private func updateNativeGasReserve() {
    guard let sell, sell.quoteAddress.lowercased() == SwapSigner.native,
          let balance = sell.balance, let gasLimit, gasLimit > 0 else { return }
    let price: Decimal
    if gasSpeed == .custom, let legacyGasPrice {
      price = legacyGasPrice
    } else if gasSpeed == .custom, let customFee {
      price = customFee.base + customFee.priority
    } else if let gasSuggestions {
      price = gasSuggestions.maxFee(for: gasSpeed)
    } else {
      return
    }
    let fee = Decimal(gasLimit) * price / pow(10, 18)
    guard fee > 0 else { return }
    if let range = nativeGasFeeRange, fee >= range.lower && fee <= range.upper { return }
    let previousMaximum = nativeGasReserve.map { max(0, balance - $0) } ?? balance
    let wasMaximum = sellAmount == previousMaximum
    let upper = fee * Decimal(string: "1.5")!
    nativeGasFeeRange = (fee * Decimal(string: "0.5")!, upper)
    nativeGasReserve = upper
    if wasMaximum {
      var value = max(0, balance - upper)
      var rounded = Decimal()
      NSDecimalRound(&rounded, &value, sell.decimals, .down)
      amount = AmountFormatting.plainString(rounded)
      sliderDerivedAmount = amount
    }
  }

  // useSwapInputsController.ts:132–164; decimalFormatter.ts:35–92.
  private var formattedSellAmount: String {
    guard let value = sellAmount, let sell else { return entryMethod == .inputAmount ? amount : "" }
    if let maximum = maxSwappable, maximum > 0, value == maximum {
      var display = AmountFormatting.significantDecimals(value, decimals: sell.decimals)
      if display.contains(".") {
        while display.last == "0" { display.removeLast() }
        if display.last == "." { display.removeLast() }
      }
      return display
    }
    guard amountFromSlider || entryMethod != .inputAmount, value > 0 else { return amount }
    let number = NSDecimalNumber(decimal: value).doubleValue
    let order = Int(floor(log10(number)))
    let price = NSDecimalNumber(decimal: inputNativePrice ?? 0).doubleValue
    let cents = price > 0 ? Int(round(max(0, log10(price / 0.01)))) : 6
    let fraction = AmountFormatting.plainString(value).split(separator: ".", omittingEmptySubsequences: false).dropFirst().first ?? ""
    let significant = fraction.firstIndex(where: { $0 != "0" }).map { fraction.distance(from: fraction.startIndex, to: $0) + 1 } ?? 0
    let stableMinimum = sell.walletAsset?.type == "stablecoin" ? 2 : 0
    let minimum = order < 1 ? max(stableMinimum, significant) : stableMinimum
    let maximum = max(minimum, order < 1 ? max(2, cents, significant + 1) : max(order > 2 ? 0 : 2, cents - order))
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.roundingMode = .up
    formatter.minimumFractionDigits = min(20, minimum)
    formatter.maximumFractionDigits = min(20, maximum)
    return formatter.string(from: NSDecimalNumber(decimal: value)) ?? AmountFormatting.plainString(value)
  }

  private func displayedAmount(isSell: Bool) -> String {
    if isSell {
      return entryMethod == .inputAmount ? amount : sellAmount.map(AmountFormatting.plainString) ?? ""
    }
    return entryMethod == .outputAmount ? outputAmount : quotedOutput.map(AmountFormatting.plainString) ?? ""
  }

  private func pasteAmount(_ value: String?, isSell: Bool) {
    guard isSell || !outputQuotesDisabled else { return }
    guard let value else { return }
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
    guard !text.isEmpty, text.count <= 78,
          text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
          text.filter({ $0 == "." }).count <= 1,
          let parsed = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), parsed >= 0,
          AmountFormatting.decimalPlaces(parsed) <= (isSell ? sell?.decimals ?? 18 : buy?.decimals ?? 18) else { return }
    focusedEntry = isSell ? .inputAmount : .outputAmount
    entryMethod = focusedEntry
    amountFromSlider = false
    sliderDerivedAmount = nil
    if isSell { amount = text } else { outputAmount = text }
  }

  private func updateAmount(_ key: String) {
    guard !outputQuotesDisabled || (focusedEntry != .outputAmount && focusedEntry != .outputNative) else { return }
    let value: Decimal?
    switch focusedEntry {
    case .inputAmount: value = sellAmount
    case .inputNative: value = sellAmount.flatMap { value in inputNativePrice.map { value * $0 } }
    case .outputAmount: value = quotedOutput
    case .outputNative: value = quotedOutput.flatMap { value in outputNativePrice.map { value * $0 } }
    }
    var text: String
    if focusedEntry == entryMethod {
      switch focusedEntry {
      case .inputAmount: text = amount
      case .inputNative: text = nativeAmount
      case .outputAmount: text = outputAmount
      case .outputNative: text = outputNativeAmount
      }
    } else {
      text = value.map(AmountFormatting.plainString) ?? ""
    }
    let decimals: Int
    switch focusedEntry {
    case .inputAmount: decimals = sell?.decimals ?? 18
    case .outputAmount: decimals = buy?.decimals ?? 18
    case .inputNative, .outputNative: decimals = selectedCurrency.decimals
    }
    if key == "delete" {
      if !text.isEmpty { text.removeLast() }
    } else if key == "." {
      if !text.contains(".") && decimals > 0 { text = text.isEmpty ? "0." : text + "." }
    } else {
      guard text.count < 78 else { return }
      if let point = text.firstIndex(of: "."),
         text.distance(from: text.index(after: point), to: text.endIndex) >= decimals { return }
      text = text == "0" ? key : text + key
    }
    entryMethod = focusedEntry
    amountFromSlider = false
    sliderDerivedAmount = nil
    switch focusedEntry {
    case .inputAmount: amount = text
    case .inputNative: nativeAmount = text
    case .outputAmount: outputAmount = text
    case .outputNative: outputNativeAmount = text
    }
  }

  private func refreshQuote() async {
    guard !sliderDragging, !holdingSwap, !executing else { return }
    let requestedInputsID = quoteInputsID
    if quoteRequestID != requestedInputsID { quote = nil }
    let outputDriven = entryMethod == .outputAmount || entryMethod == .outputNative
    let value = outputDriven ? requestedOutput : sellAmount
    error = nil
    quoteErrorCode = nil
    guard let sell, let buy, sell.id != buy.id, let owner = app.account?.address,
          let value, value > 0,
          AmountFormatting.decimalPlaces(value) <= (outputDriven ? buy.decimals : sell.decimals) else { quote = nil; return }
    guard TransferNetwork.broadcasting(chainId: sell.chainId) != nil else {
      error = L.t("walletconnect.errors.request_unsupported_network")
      return
    }
    do {
      try await Task.sleep(for: .milliseconds(350))
      guard !executing, !sliderDragging, !holdingSwap else { return }
      let request = SwapQuoteRequest(chainId: sell.chainId, toChainId: buy.chainId, fromAddress: owner, sellTokenAddress: sell.quoteAddress,
                                     buyTokenAddress: buy.quoteAddress,
                                     sellAmount: outputDriven ? nil : Units.baseUnits(value, decimals: sell.decimals),
                                     buyAmount: outputDriven ? Units.baseUnits(value, decimals: buy.decimals) : nil,
                                     slippage: AmountFormatting.plainString(Decimal(slippageTenths) / 10),
                                     currency: currencyCode)
      while !Task.isCancelled {
        let fetchID = UUID()
        quoteFetchID = fetchID
        do {
          defer { if quoteFetchID == fetchID { quoteFetchID = nil } }
          do {
            let result = try await SwapQuoteClient().quote(request)
            try Task.checkCancellation()
            guard quoteInputsID == requestedInputsID, !sliderDragging, !holdingSwap, !executing else { return }
            guard result.chainId == sell.chainId, result.from.lowercased() == owner.lowercased(),
                  result.sellTokenAddress.lowercased() == sell.quoteAddress.lowercased(),
                  result.buyTokenAddress.lowercased() == buy.quoteAddress.lowercased(),
                  (request.sellAmount.map { result.sellAmount == $0 } ?? (result.buyAmount == request.buyAmount)) else { throw SwapExecutionError.invalidQuote }
            if sell.chainId != buy.chainId {
              guard result.swapType == "cross-chain", result.targets(owner) else { throw SwapExecutionError.invalidQuote }
            }
            quote = result
            quoteRequestID = requestedInputsID
            quoteUpdatedAt = Date()
            error = nil
            quoteErrorCode = nil
          } catch is CancellationError {
            return
          } catch {
            guard !Task.isCancelled, quoteInputsID == requestedInputsID else { return }
            quote = nil
            quoteErrorCode = (error as? SwapQuoteClient.QuoteFailure).map { $0.error_code ?? 501 }
            self.error = error.localizedDescription
          }
        }
        try await Task.sleep(for: .seconds(12))
      }
    } catch is CancellationError { } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }

  private func execute(_ quote: SwapQuote) async {
    guard !executing, hasEnoughBalance, quoteIsCurrent,
          self.quote?.sellAmount == quote.sellAmount, self.quote?.buyAmount == quote.buyAmount,
          self.quote?.data == quote.data, self.quote?.to == quote.to, self.quote?.value == quote.value,
          let account = app.account, !account.isReadOnly, let sell, let buy else { return }
    executing = true
    defer { executing = false }
    do {
      let fee: TransferSigner.Fee?
      if let gasSuggestions {
        let base = gasSpeed == .custom ? (customFee?.base ?? gasSuggestions.maxBaseFee(for: .normal)) : gasSuggestions.maxBaseFee(for: gasSpeed)
        let priority = gasSpeed == .custom ? (customFee?.priority ?? gasSuggestions.priority(for: .normal)) : gasSuggestions.priority(for: gasSpeed)
        fee = gasSuggestions.isEIP1559
          ? .eip1559(maxFee: AmountFormatting.plainString(base + priority), priorityFee: AmountFormatting.plainString(priority))
          : .legacy(AmountFormatting.plainString(gasSpeed == .custom ? (legacyGasPrice ?? gasSuggestions.maxFee(for: .normal)) : gasSuggestions.maxFee(for: gasSpeed)))
      } else {
        fee = nil
      }
      guard let network = TransferNetwork.broadcasting(chainId: quote.chainId) else { throw SwapExecutionError.unsupported }
      if let review = atomicReview, atomicReviewKey == atomicKey {
        let service = DelegationExecutionService(remoteConfig: remoteConfig)
        let execution = try await service.execute(review, wallet: app.walletService, fee: fee)
        let call = try SwapSigner.prepare(quote)
        let pending: PendingSend
        switch execution {
        case .managed(let status):
          pending = PendingSend(hash: status.originHash ?? status.executionId, from: account.address, to: call.to,
            contract: sell.address == "eth" ? nil : sell.address, amountUnits: quote.sellAmount,
            gasLimit: nil, nonce: nil, chainID: quote.chainId, symbol: sell.symbol, assetName: sell.name,
            iconURL: sell.icon, decimals: sell.decimals, createdAt: Date(), action: "swap", maxFee: nil, priorityFee: nil,
            swapOutput: PendingSend.SwapOutput(symbol: buy.symbol, name: buy.name, iconURL: buy.icon,
              amountUnits: quote.buyAmount, decimals: buy.decimals, address: buy.address, chainID: buy.chainId, price: outputNativePrice),
            price: inputNativePrice, priceCurrency: currencyCode,
            relayExecutionID: status.executionId, relayDestinationTxHashes: status.destinationHashes)
        case .wallet(let receipt):
          pending = PendingSend(hash: receipt.hash, from: account.address, to: receipt.to,
            contract: sell.address == "eth" ? nil : sell.address, amountUnits: quote.sellAmount,
            gasLimit: receipt.gasLimit, nonce: receipt.nonce, chainID: quote.chainId, symbol: sell.symbol, assetName: sell.name,
            iconURL: sell.icon, decimals: sell.decimals, createdAt: Date(), action: "swap",
            maxFee: receipt.maxFeePerGas, priorityFee: receipt.maxPriorityFeePerGas, gasPricingType: receipt.gasPricingType,
            call: PendingSend.Call(to: receipt.to, value: receipt.value, data: receipt.data),
            swapOutput: PendingSend.SwapOutput(symbol: buy.symbol, name: buy.name, iconURL: buy.icon,
              amountUnits: quote.buyAmount, decimals: buy.decimals, address: buy.address, chainID: buy.chainId, price: outputNativePrice),
            price: inputNativePrice, priceCurrency: currencyCode,
            isDelegation: receipt.requiresDelegationAuthorization)
        }
        PendingSendStore.save(pending)
        if let asset = buy.walletAsset { RecentSwapsStore.shared.record(asset) }
        reviewing = false
        dismiss()
        onSubmitted?()
        return
      }
      let result = try await SwapSigner.execute(quote, owner: account.address, network: network, fee: fee, outputAsset: buy.walletAsset, networks: networks)
      let maximum: String
      let priority: String
      let pricingType: String
      let legacyPrice: String?
      switch result.fee {
      case .legacy(let gasPrice): maximum = gasPrice; priority = gasPrice; pricingType = "legacy"; legacyPrice = gasPrice
      case .eip1559(let maxFee, let priorityFee): maximum = maxFee; priority = priorityFee; pricingType = "eip1559"; legacyPrice = nil
      }
      PendingSendStore.save(PendingSend(
        hash: result.hash, from: account.address, to: result.call.to,
        contract: sell.address == "eth" ? nil : sell.address,
        amountUnits: quote.sellAmount, gasLimit: result.gasLimit, nonce: result.nonce, chainID: quote.chainId,
        symbol: sell.symbol, assetName: sell.name, iconURL: sell.icon, decimals: sell.decimals,
        createdAt: Date(), action: "swap", maxFee: maximum, priorityFee: priority, gasPricingType: pricingType, legacyGasPrice: legacyPrice,
        call: PendingSend.Call(to: result.call.to, value: result.call.value, data: result.call.data),
        swapOutput: PendingSend.SwapOutput(symbol: buy.symbol, name: buy.name, iconURL: buy.icon,
                                           amountUnits: quote.buyAmount, decimals: buy.decimals, address: buy.address, chainID: buy.chainId, price: outputNativePrice),
        price: inputNativePrice, priceCurrency: currencyCode))
      reviewing = false
      dismiss()
      onSubmitted?()
      Task {
        try? await SwapSigner.waitForReceipt(result.hash, rpc: network.rpc)
        await UserAssetsStore().refresh(app: app)
      }
    } catch { self.error = error.localizedDescription }
  }
}

// SwapInputValuesCaret.tsx:40-69,94-116; constants.ts:67.
private struct SwapCaret: View {
  let color: Color
  let native: Bool
  @State private var started = Date()

  var body: some View {
    TimelineView(.animation) { context in
      let elapsed = context.date.timeIntervalSince(started).truncatingRemainder(dividingBy: 1)
      let phase = elapsed < 0.7 ? (elapsed - 0.4) / 0.3 : (elapsed - 0.7) / 0.3
      let fade = caretCurve(max(0, phase))
      let opacity = AppEnvironment.isTest || elapsed < 0.4 ? 1 : elapsed < 0.7 ? 1 - fade : fade
      RoundedRectangle(cornerRadius: 1).fill(color)
        .frame(width: native ? 1.5 : 2, height: native ? 19 : 32)
        .opacity(opacity)
    }
    .accessibilityHidden(true)
  }

  private func caretCurve(_ x: Double) -> Double {
    var low = 0.0
    var high = 1.0
    for _ in 0..<12 {
      let t = (low + high) / 2
      let inverse = 1 - t
      let value = 3 * inverse * inverse * t * 0.87 + 3 * inverse * t * t * 0.13 + t * t * t
      if value < x { low = t } else { high = t }
    }
    let t = (low + high) / 2
    return 3 * (1 - t) * t * t + t * t * t
  }
}

