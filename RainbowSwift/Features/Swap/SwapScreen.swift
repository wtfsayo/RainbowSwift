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
  let icon: URL?
  let balance: Decimal?
  let priceUSD: Decimal?
  var id: String { walletAsset?.id ?? address.lowercased() }
  var quoteAddress: String { address.lowercased() == "eth" ? "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE" : address }

  init(_ asset: WalletAsset) {
    walletAsset = asset
    address = asset.isNativeAsset ? "eth" : asset.address
    symbol = asset.symbol
    name = asset.name
    decimals = asset.decimals
    icon = asset.iconURL
    balance = asset.amount
    priceUSD = asset.priceUSD.map { Decimal($0) }
  }
}

private enum SwapEntry { case inputAmount, inputNative, outputAmount, outputNative }

struct SwapScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  /// Explicit params when pushed over another sheet (expanded asset); app-level presentations use `router.swapPrefill`.
  private let prefill: SwapPrefill?

  init(prefill: SwapPrefill? = nil) { self.prefill = prefill }

  @Environment(\.dismiss) private var dismiss
  @State private var sell: SwapAsset?
  @State private var buy: SwapAsset?
  @State private var amount = ""
  @State private var nativeAmount = ""
  @State private var outputAmount = ""
  @State private var outputNativeAmount = ""
  @State private var focusedEntry: SwapEntry = .inputAmount
  @State private var entryMethod: SwapEntry = .inputAmount
  @State private var flipRotation = 0.0
  @Namespace private var panelNamespace
  @State private var sliderDragging = false
  @State private var holdingSwap = false
  @State private var deleteTask: Task<Void, Never>?
  @State private var slippageTenths = 50
  @State private var quote: SwapQuote?
  @State private var quoteRequestID = ""
  @State private var error: String?
  @State private var searchingSell: Bool?
  @State private var reviewing = false
  @State private var executing = false
  @State private var explain: ExplainType?
  @State private var transactionHash: String?
  @State private var quoteUpdatedAt: Date?
  @State private var nativeGasReserve: Decimal?
  @State private var gasSuggestions: SendGasSuggestions?
  @Environment(\.colorScheme) private var colorScheme
  @State private var gasSpeed: SendGasSpeed = .normal
  @State private var customFee: (base: Decimal, priority: Decimal)?
  @State private var legacyGasPrice: Decimal?
  @State private var gasLimit: Int?
  @State private var editingGas = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var sellAmount: Decimal? {
    if entryMethod == .outputAmount || entryMethod == .outputNative {
      guard let quote, let sell else { return nil }
      return AmountFormatting.decimalAmount(raw: quote.sellAmount, decimals: sell.decimals)
    }
    let text = entryMethod == .inputNative ? nativeAmount : amount
    guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    guard entryMethod == .inputNative else { return value }
    guard let price = sell?.priceUSD, price > 0 else { return nil }
    var converted = value / price
    var rounded = Decimal()
    NSDecimalRound(&rounded, &converted, sell?.decimals ?? 18, .down)
    return rounded
  }

  private var requestedOutput: Decimal? {
    let text = entryMethod == .outputNative ? outputNativeAmount : outputAmount
    guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    guard entryMethod == .outputNative else { return value }
    guard let price = buy?.priceUSD, price > 0 else { return nil }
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
    guard let nativeGasReserve else { return nil }
    return max(0, balance - nativeGasReserve)
  }

  private var quoteInputsID: String { "\(sell?.id ?? "")|\(buy?.id ?? "")|\(amount)|\(nativeAmount)|\(outputAmount)|\(outputNativeAmount)|\(entryMethod)|\(slippageTenths)|\(app.account?.address ?? "")" }
  private var requestID: String { "\(quoteInputsID)|\(sliderDragging)|\(holdingSwap)" }

  private var sellColor: Color {
    guard let value = sell?.walletAsset?.primaryColor?.trimmingCharacters(in: CharacterSet(charactersIn: "#")),
          let hex = UInt32(value, radix: 16), value.count == 6 else {
      return Color(hex: colorScheme == .dark ? 0x677483 : 0x25292E)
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

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 36, height: 36) }
          .buttonStyle(.pressAnimation())
        Spacer()
        RText(L.t("swap.modal_types.swap"), .body17, weight: .heavy)
        Spacer()
        Color.clear.frame(width: 36, height: 36)
      }.padding(.horizontal, 20)
      Spacer().frame(height: 29)
      if searchingSell == true {
        tokenSearch(isSell: true)
      } else {
        assetPanel(sell, isSell: true)
          .matchedGeometryEffect(id: sell?.id ?? "sell", in: panelNamespace)
      }
      if searchingSell == nil {
      Button {
        let output = quote.flatMap { q in buy.map { AmountFormatting.decimalAmount(raw: q.buyAmount, decimals: $0.decimals) } }
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) {
          let previous = sell
          sell = buy
          buy = previous
          amount = output.map(AmountFormatting.plainString) ?? ""
          nativeAmount = ""
          entryMethod = .inputAmount
          focusedEntry = .inputAmount
          outputAmount = ""
          outputNativeAmount = ""
          flipRotation += 180
        }
        nativeGasReserve = nil
      } label: {
        Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .bold))
          .rotationEffect(.degrees(flipRotation))
          .foregroundStyle(RColor.label).frame(width: 30, height: 30)
          .background(RColor.fill, in: Circle())
      }.buttonStyle(.pressAnimation())
      }
      if searchingSell == false {
        tokenSearch(isSell: false)
      } else {
        assetPanel(buy, isSell: false)
          .matchedGeometryEffect(id: buy?.id ?? "buy", in: panelNamespace)
      }
      if searchingSell == nil {
      SwapAmountSlider(
        fraction: maxSwappable.flatMap { $0 > 0 ? min(1, max(0, NSDecimalNumber(decimal: (sellAmount ?? 0) / $0).doubleValue)) : nil } ?? 0,
        hasBalance: (maxSwappable ?? 0) > 0,
        icon: sell?.icon,
        symbol: sell?.symbol ?? "",
        quoteUpdatedAt: quote == nil ? nil : quoteUpdatedAt,
        assetColor: sellColor,
        onDraggingChanged: { sliderDragging = $0 }
      ) { fraction in
        guard let balance = maxSwappable, balance > 0 else { return }
        var raw = balance * Decimal(fraction)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, sell?.decimals ?? 18, .down)
        amount = AmountFormatting.plainString(rounded)
        focusedEntry = .inputAmount
        entryMethod = .inputAmount
      }
      if let error { RText(error, .caption13, color: RColor.negative).padding(.horizontal, 20) }
      numberPad
      Spacer()
      if let transactionHash {
        RText("Transaction submitted", .sub15, color: RColor.positive)
        RText(transactionHash, .caption13, token: .labelSecondary, numberOfLines: 1).padding(.horizontal, 20)
      } else {
        Button { reviewing = true } label: {
          RText(sell == nil || buy == nil ? L.t("swap.actions.select_token") : (sellAmount ?? 0) <= 0 ? L.t("swap.actions.enter_amount") : !hasEnoughBalance ? L.t("swap.actions.insufficient_funds") : error != nil ? L.t("swap.actions.quote_error") : quote == nil ? L.t("swap.actions.fetching_prices") : L.t("swap.actions.review"), .body17, weight: .heavy).frame(maxWidth: .infinity).frame(height: 54)
            .background(Color.swapPurple, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.pressAnimation())
        .disabled(quote == nil || !hasEnoughBalance || app.account?.isReadOnly != false)
        .opacity(quote == nil || !hasEnoughBalance ? 0.4 : 1)
        .padding(.horizontal, 20)
      }
      }
    }
    .padding(.vertical, 12)
    .background(RColor.surfacePrimary.ignoresSafeArea())
    .task(id: requestID) { await refreshQuote() }
    .task(id: quoteUpdatedAt) {
      guard let quote, let owner = app.account?.address else { return }
      do {
        let call = try SwapSigner.prepare(quote)
        guard let value = Decimal(string: call.value, locale: Locale(identifier: "en_US_POSIX")) else { return }
        let rpc = TransferNetwork.active.rpc
        let gas = try await rpc.estimateGas(from: owner, to: call.to, value: value, data: call.data)
        let price = try await rpc.gasPrice()
        try Task.checkCancellation()
        gasLimit = NSDecimalNumber(decimal: gas * Decimal(string: "1.2")!).intValue
        nativeGasReserve = gas * Decimal(string: "1.2")! * price / pow(10, 18)
      } catch is CancellationError {
        return
      } catch {
        nativeGasReserve = nil
      }
    }
    .task {
      do { gasSuggestions = try await SendGasSuggestions.fetch(network: .active) }
      catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    .onDisappear { deleteTask?.cancel() }
    .onAppear {
      guard let prefill = self.prefill ?? router.swapPrefill else { return }
      sell = prefill.inputAsset.map(SwapAsset.init)
      buy = prefill.outputAsset.map(SwapAsset.init)
      router.clearSwapPrefill()
    }
    .sheet(isPresented: $reviewing) { review }
    .explainSheet(item: $explain)
    .accessibilityIdentifier("swap-screen")
  }

  private func tokenSearch(isSell: Bool) -> some View {
    SwapTokenList(side: isSell ? .sell : .buy, inputAsset: sell?.walletAsset, onCancel: {
      withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = nil }
    }) { selected in
      let asset = SwapAsset(selected)
      if isSell {
        sell = asset
        nativeGasReserve = nil
        if entryMethod == .inputNative && (asset.priceUSD ?? 0) <= 0 { entryMethod = .inputAmount; focusedEntry = .inputAmount }
      } else {
        buy = asset
        if entryMethod == .outputNative && (asset.priceUSD ?? 0) <= 0 { entryMethod = .outputAmount; focusedEntry = .outputAmount }
      }
      withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = nil }
    }
    .frame(maxHeight: .infinity)
    .background(RColor.surfacePrimaryElevated, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    .padding(.horizontal, 12)
    .transition(reduceMotion ? .identity : .opacity)
  }

  private func assetPanel(_ asset: SwapAsset?, isSell: Bool) -> some View {
    VStack(spacing: 16) {
      HStack(spacing: 10) {
        if let asset { RainbowCoinIcon(icon: asset.icon, symbol: asset.symbol, size: 36) }
        else { Color.clear.frame(width: 36, height: 36) }
        Button {
          focusedEntry = isSell ? .inputAmount : .outputAmount
        } label: {
          let displayed: String = isSell
            ? (entryMethod == .inputAmount ? amount : sellAmount.map(AmountFormatting.plainString) ?? "")
            : (entryMethod == .outputAmount ? outputAmount : quotedOutput.map(AmountFormatting.plainString) ?? "")
          RText(displayed.isEmpty ? "0" : displayed, .heading30, weight: .bold, numberOfLines: 1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(.plain)
        .contextMenu {
          Button(L.t("copy")) { UIPasteboard.general.string = displayedAmount(isSell: isSell) }
          Button(L.t("paste")) { pasteAmount(UIPasteboard.general.string, isSell: isSell) }
        }
        Button { withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8)) { searchingSell = isSell } } label: {
          HStack(spacing: 5) {
            RText(asset?.symbol ?? L.t("swap.select"), .sub15, weight: .heavy)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
          }.padding(.horizontal, 12).frame(height: 36).background(RColor.fill, in: Capsule())
        }.buttonStyle(.pressAnimation())
      }
      HStack {
        let value = isSell ? sellAmount : quotedOutput
        let nativeEntry: SwapEntry = isSell ? .inputNative : .outputNative
        let nativeText = isSell ? nativeAmount : outputNativeAmount
        Button { focusedEntry = nativeEntry } label: {
          let display = entryMethod == nativeEntry
            ? "$\(nativeText.isEmpty ? "0" : nativeText)"
            : AmountFormatting.nativeDisplay((value ?? 0) * (asset?.priceUSD ?? 0))
          RText(display, .body17, weight: .heavy, token: .labelTertiary)
        }
        .buttonStyle(.plain)
        .disabled((asset?.priceUSD ?? 0) <= 0)
        Spacer()
        let balanceLabel = asset.map { ($0.balance ?? 0) > 0 ? AmountFormatting.balanceDisplay($0.balance ?? 0, decimals: $0.decimals, symbol: $0.symbol) : L.t("swap.no_balance") } ?? (isSell ? L.t("swap.token_to_swap") : L.t("swap.token_to_get"))
        Button {
          guard isSell, let maximum = maxSwappable else { return }
          amount = AmountFormatting.plainString(maximum)
          focusedEntry = .inputAmount
          entryMethod = .inputAmount
        } label: {
          RText(balanceLabel, .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
            .padding(.horizontal, 5).frame(height: 20)
            .overlay(RoundedRectangle(cornerRadius: 8.5).stroke(RColor.separator, lineWidth: 1))
        }.buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 16).frame(height: 104)
    .background(RColor.surfacePrimaryElevated, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .padding(.horizontal, 12)
  }

  private var review: some View {
    VStack(spacing: 24) {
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
        SwapReviewPanel(networkName: "Ethereum", networkIcon: nil, minimumOrMaximum: value,
                        isInputBased: !outputDriven, rainbowFeeAmount: feeAmount, rainbowFeePercent: percent,
                        slippageTenths: $slippageTenths,
                        gas: AnyView(SendGasButton(suggestions: gasSuggestions, speed: $gasSpeed, gasLimit: gasLimit,
                                                   customFee: customFee, ethPrice: app.nativeAssetPrice(chainId: 1),
                                                   networkName: "Ethereum") { editingGas = true }))
        if let error { RText(error, .caption13, color: RColor.negative) }
        if executing { ProgressView() } else {
          SwapHoldButton(disabled: !hasEnoughBalance, color: .swapPurple, textColor: RColor.label, onPressingChanged: { holdingSwap = $0 }) {
            Task { await execute(quote) }
          }
        }
      }
    }
    .padding(20)
    .presentationDetents([.height(412)])
    .presentationDragIndicator(.visible)
    .sheet(isPresented: $editingGas) {
      if let gasSuggestions {
        SwapGasPanel(suggestions: gasSuggestions, speed: $gasSpeed, customFee: $customFee,
                     legacyGasPrice: $legacyGasPrice, gasLimit: gasLimit, ethPrice: app.nativeAssetPrice(chainId: 1))
          .padding(.top, 20)
          .presentationDetents([.height(274)])
      }
    }
  }

  private var numberPad: some View {
    VStack(spacing: 6) {
      Rectangle().fill(RColor.separator).frame(height: 1)
      ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [".", "0", "delete"]], id: \.self) { row in
        HStack(spacing: 6) {
          ForEach(row, id: \.self) { key in
            Button {
              if key != "delete" || deleteTask == nil { updateAmount(key) }
            } label: {
              Group {
                if key == "delete" {
                  Image(systemName: "delete.left").font(.system(size: 22, weight: .semibold))
                } else {
                  RText(key, .heading26, weight: .semibold)
                }
              }
              .foregroundStyle(RColor.label)
              .frame(maxWidth: .infinity).frame(height: 46)
              .background(key == "." || key == "delete" ? Color.clear : RColor.separatorSecondary,
                          in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.95))
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.207).onEnded { _ in
              guard key == "delete" else { return }
              deleteTask?.cancel()
              deleteTask = Task { @MainActor in
                while !Task.isCancelled {
                  updateAmount("delete")
                  try? await Task.sleep(for: .milliseconds(69))
                }
              }
            })
            .simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { _ in
              if key == "delete" {
                deleteTask?.cancel()
                deleteTask = nil
              }
            })
            .accessibilityLabel(key == "delete" ? L.t("button.delete") : key)
          }
        }
      }
    }
    .padding(.horizontal, 6)
    .frame(height: 209, alignment: .top)
  }

  private func displayedAmount(isSell: Bool) -> String {
    if isSell {
      return entryMethod == .inputAmount ? amount : sellAmount.map(AmountFormatting.plainString) ?? ""
    }
    return entryMethod == .outputAmount ? outputAmount : quotedOutput.map(AmountFormatting.plainString) ?? ""
  }

  private func pasteAmount(_ value: String?, isSell: Bool) {
    guard let value else { return }
    let text = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
    guard !text.isEmpty, text.count <= 78,
          text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
          text.filter({ $0 == "." }).count <= 1,
          let parsed = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")), parsed >= 0,
          AmountFormatting.decimalPlaces(parsed) <= (isSell ? sell?.decimals ?? 18 : buy?.decimals ?? 18) else { return }
    focusedEntry = isSell ? .inputAmount : .outputAmount
    entryMethod = focusedEntry
    if isSell { amount = text } else { outputAmount = text }
  }

  private func updateAmount(_ key: String) {
    let value: Decimal?
    switch focusedEntry {
    case .inputAmount: value = sellAmount
    case .inputNative: value = sellAmount.flatMap { value in sell?.priceUSD.map { value * $0 } }
    case .outputAmount: value = quotedOutput
    case .outputNative: value = quotedOutput.flatMap { value in buy?.priceUSD.map { value * $0 } }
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
    case .inputNative, .outputNative: decimals = 2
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
    switch focusedEntry {
    case .inputAmount: amount = text
    case .inputNative: nativeAmount = text
    case .outputAmount: outputAmount = text
    case .outputNative: outputNativeAmount = text
    }
  }

  private func refreshQuote() async {
    guard !sliderDragging, !holdingSwap, !executing else { return }
    if quoteRequestID != quoteInputsID {
      quote = nil
      quoteRequestID = quoteInputsID
    }
    let outputDriven = entryMethod == .outputAmount || entryMethod == .outputNative
    let value = outputDriven ? requestedOutput : sellAmount
    error = nil
    guard let sell, let buy, sell.id != buy.id, let owner = app.account?.address,
          let value, value > 0,
          AmountFormatting.decimalPlaces(value) <= (outputDriven ? buy.decimals : sell.decimals) else { quote = nil; return }
    guard sell.walletAsset?.chainId == 1, buy.walletAsset?.chainId == 1 else {
      error = L.t("walletconnect.errors.request_unsupported_network")
      return
    }
    do {
      try await Task.sleep(for: .milliseconds(350))
      guard !executing, !sliderDragging, !holdingSwap else { return }
      let request = SwapQuoteRequest(chainId: 1, toChainId: 1, fromAddress: owner, sellTokenAddress: sell.quoteAddress,
                                     buyTokenAddress: buy.quoteAddress,
                                     sellAmount: outputDriven ? nil : Units.baseUnits(value, decimals: sell.decimals),
                                     buyAmount: outputDriven ? Units.baseUnits(value, decimals: buy.decimals) : nil,
                                     slippage: String(slippageTenths * 10))
      while !Task.isCancelled {
        do {
          let result = try await SwapQuoteClient().quote(request)
          try Task.checkCancellation()
          guard result.chainId == 1, result.from.lowercased() == owner.lowercased(),
                result.sellTokenAddress.lowercased() == sell.quoteAddress.lowercased(),
                result.buyTokenAddress.lowercased() == buy.quoteAddress.lowercased(),
                (request.sellAmount.map { result.sellAmount == $0 } ?? (result.buyAmount == request.buyAmount)) else { throw SwapExecutionError.invalidQuote }
          quote = result
          quoteUpdatedAt = Date()
          error = nil
        } catch is CancellationError {
          return
        } catch {
          guard !Task.isCancelled else { return }
          quote = nil
          self.error = error.localizedDescription
        }
        try await Task.sleep(for: .seconds(12))
      }
    } catch is CancellationError { } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
  }

  private func execute(_ quote: SwapQuote) async {
    guard !executing, hasEnoughBalance, let updated = quoteUpdatedAt,
          Date().timeIntervalSince(updated) < 12,
          self.quote?.sellAmount == quote.sellAmount, self.quote?.buyAmount == quote.buyAmount,
          let account = app.account, !account.isReadOnly, let sell, let buy else { return }
    executing = true
    defer { executing = false }
    do {
      let fee: TransferSigner.Fee?
      if let gasSuggestions {
        let base = gasSpeed == .custom ? (customFee?.base ?? gasSuggestions.maxBaseFee(for: .normal)) : gasSuggestions.maxBaseFee(for: gasSpeed)
        let priority = gasSpeed == .custom ? (customFee?.priority ?? gasSuggestions.priority(for: .normal)) : gasSuggestions.priority(for: gasSpeed)
        fee = .eip1559(maxFee: AmountFormatting.plainString(base + priority), priorityFee: AmountFormatting.plainString(priority))
      } else {
        fee = nil
      }
      let result = try await SwapSigner.execute(quote, owner: account.address, fee: fee, outputAsset: buy.walletAsset)
      let maximum: String
      let priority: String
      switch result.fee {
      case .legacy(let gasPrice): maximum = gasPrice; priority = gasPrice
      case .eip1559(let maxFee, let priorityFee): maximum = maxFee; priority = priorityFee
      }
      PendingSendStore.save(PendingSend(
        hash: result.hash, from: account.address, to: result.call.to,
        contract: sell.address == "eth" ? nil : sell.address,
        amountUnits: quote.sellAmount, gasLimit: result.gasLimit, nonce: result.nonce, chainID: quote.chainId,
        symbol: sell.symbol, assetName: sell.name, iconURL: sell.icon, decimals: sell.decimals,
        createdAt: Date(), action: "swap", maxFee: maximum, priorityFee: priority,
        call: PendingSend.Call(to: result.call.to, value: result.call.value, data: result.call.data),
        swapOutput: PendingSend.SwapOutput(symbol: buy.symbol, name: buy.name, iconURL: buy.icon,
                                           amountUnits: quote.buyAmount, decimals: buy.decimals, address: buy.address)))
      transactionHash = result.hash
      reviewing = false
    } catch { self.error = error.localizedDescription }
  }
}

