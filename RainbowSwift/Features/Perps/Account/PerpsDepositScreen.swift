// Port of src/features/perps/screens/perps-deposit-withdraw-screen/PerpsDepositScreen.tsx
// and src/systems/funding/components/DepositScreen.tsx.
import SwiftUI

struct PerpsDepositScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(PerpsStore.self) private var store
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.dismiss) private var dismiss
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.colorScheme) private var colorScheme
  @State private var selected: WalletAsset?
  @State private var amount = "0"
  @State private var progress = 25.0
  @State private var processing = false
  @State private var loadingQuote = false
  @State private var error: String?
  @State private var quote: PerpsDepositExecution.Quote?
  @State private var quotedKey: String?
  @State private var isAtMax = false
  @State private var nativeAmount = "0"
  @State private var enteringNative = true
  @State private var selectingAsset = false
  @State private var quoteFailed = false
  @State private var gasSuggestions: GasSuggestions?
  @State private var gasSpeed = GasSpeed.fast
  @State private var gasLimit: Int?
  @State private var nativePrice: Double?
  @State private var review: PerpsDepositExecution.Review?
  @State private var lastInteractionWasSlider = true

  private var assets: [WalletAsset] { (app.assetStore.userAssets ?? []).filter { $0.amount > 0 && $0.chainId != PerpsDepositExecution.hypercoreChainID } }
  private var maxSwappable: Decimal {
    guard let selected else { return 0 }
    guard selected.isNativeAsset, let gasSuggestions, let gasLimit else { return selected.amount }
    return max(0, selected.amount - Decimal(gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed) / pow(Decimal(10), selected.decimals))
  }
  private var feeText: String? {
    guard let gasSuggestions, let gasLimit, let nativePrice else { return nil }
    return perpsFormatUSD(Decimal(gasLimit) * gasSuggestions.maxFeePerGas(gasSpeed) / pow(Decimal(10), 18) * Decimal(nativePrice))
  }
  private var rawAmount: String? {
    guard let selected, selected.decimals >= 0, selected.decimals <= 30 else { return nil }
    let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
    guard !amount.isEmpty, parts.count <= 2,
          parts.allSatisfy({ $0.allSatisfy { $0 >= "0" && $0 <= "9" } }),
          parts.count == 1 || parts[1].count <= selected.decimals,
          let entered = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
    let value = isAtMax ? maxSwappable : entered
    guard value > 0, value <= maxSwappable else { return nil }
    let raw = AmountFormatting.plainString(value * pow(Decimal(10), selected.decimals))
    guard raw.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return nil }
    return raw
  }

  private var quoteKey: String {
    "\(app.account?.address ?? "")|\(selected?.id ?? "")|\(rawAmount ?? "")"
  }
  private var label: String {
    guard selected != nil else { return L.t("perps.deposit.confirm_button_zero_text") }
    let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) ?? 0
    if value == 0 { return L.t("perps.deposit.confirm_button_zero_text") }
    if value > maxSwappable { return L.t("perps.deposit.confirm_button_over_balance_text") }
    if quoteFailed { return L.t("perps.deposit.confirm_button_error_text") }
    if processing { return L.t("perps.deposit.confirm_button_loading_text") }
    return L.t("perps.deposit.confirm_button_text")
  }

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 0) {
      Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5).padding(.top, 8)
      HStack {
        if let account = app.account {
          Text(account.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
            .background(account.accentColor.opacity(0.25), in: Circle()).accessibilityLabel(account.displayName)
        } else { Color.clear.frame(width: 36, height: 36) }
        Spacer()
        RText(L.t("perps.deposit.title"), .title20, weight: .heavy)
        Spacer()
        Color.clear.frame(width: 36, height: 36)
      }.padding(.horizontal, 20).padding(.vertical, 8)
      }.padding(.top, topInset + 4).panModalDragRegion()
      ZStack {
      VStack(spacing: 20) {
        HStack(spacing: 10) {
          if let selected {
            RainbowCoinIcon(icon: selected.iconURL, symbol: selected.symbol, size: 40, chainBadge: selected.chainId == 1 ? nil : selected.chainBadgeURL)
            VStack(alignment: .leading, spacing: 12) {
              RText(selected.name, .body17, weight: .bold, color: assetColor, numberOfLines: 1)
              RText(selected.balanceDisplay, .caption13, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
                .padding(.horizontal, 5).frame(height: 20)
                .overlay(RoundedRectangle(cornerRadius: 8.5).stroke(RColor.separator, lineWidth: 1))
            }
          }
          Spacer()
          Button { selectingAsset = true } label: {
            HStack(spacing: 5) {
              RText(selected?.symbol ?? L.t("perps.deposit.no_balance"), .sub15, weight: .heavy, color: assetColor)
              Image(systemName: "chevron.down").foregroundStyle(assetColor)
            }.padding(.horizontal, 12).frame(height: 36).background(assetColor.opacity(0.12), in: Capsule())
          }.disabled(processing).accessibilityIdentifier("deposit-asset-selector")
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        Spacer(minLength: 0)
        HStack(spacing: 2) {
          RText(enteringNative ? "$" + FundingDepositAmount.addCommas(nativeAmount) : FundingDepositAmount.addCommas(amount), .balance, weight: .heavy, color: assetColor, numberOfLines: 1, align: .center)
            .minimumScaleFactor(0.5).monospacedDigit()
          FundingCaret(color: assetColor, value: enteringNative ? nativeAmount : amount)
        }
        Button { enteringNative.toggle() } label: {
          HStack(spacing: 4) {
            if enteringNative, let selected { RainbowCoinIcon(icon: selected.iconURL, symbol: selected.symbol, size: 16) }
            RText(enteringNative ? amount : "$" + FundingDepositAmount.addCommas(nativeAmount), .body17, weight: .bold, token: .labelSecondary)
            Image(systemName: "arrow.up.arrow.down").foregroundStyle(assetColor)
          }.padding(.horizontal, 16).padding(.vertical, 8)
        }
        Spacer(minLength: 0)
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        HStack {
          if quoteFailed {
            RText(L.t("perps.deposit.quote_error"), .sub15, weight: .bold, token: .labelTertiary)
          } else if rawAmount == nil {
            RText(L.t("perps.deposit.zero_amount_error"), .sub15, weight: .bold, token: .labelQuaternary)
          } else {
            RText(L.t("perps.deposit.receive"), .sub15, weight: .bold, token: .labelTertiary)
            Spacer()
            if loadingQuote { ProgressView() }
            else if let quote {
              RText("~" + AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: quote.receiveAmount, decimals: 8) ?? 0, decimals: 8, symbol: "USDC"), .sub15, weight: .heavy)
            }
          }
        }
      }
      .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(colorScheme == .dark ? assetColor.opacity(0.08) : RColor.Perps.lightCard, in: RoundedRectangle(cornerRadius: 40))
      .overlay(RoundedRectangle(cornerRadius: 40).strokeBorder(assetColor.opacity(0.1), lineWidth: 2.5))
      .padding(.horizontal, 12)
      if selectingAsset {
        SwapTokenList(side: .sell, inputAsset: selected, onCancel: { selectingAsset = false }) { asset in
          if selected?.chainId != asset.chainId {
            gasSuggestions = nil
            nativePrice = nil
          }
          selected = asset
          gasLimit = GasPolicy.defaultSwapLimit(chainID: asset.chainId)
          review = nil
          setProgress(progress)
          selectingAsset = false
        }
        .background(perpsBackground, in: RoundedRectangle(cornerRadius: 40))
        .clipShape(RoundedRectangle(cornerRadius: 40))
        .padding(.horizontal, 12)
      }
      }
      FundingDepositSlider(progress: progress, hasBalance: selected != nil, icon: selected?.iconURL,
        symbol: selected?.symbol ?? "", color: assetColor, onChange: { setProgress($0) }, onMax: { setProgress(100) })
      FundingNumberPad { type($0) }
      HStack(spacing: 12) {
        FundingGasButton(suggestions: gasSuggestions, speed: $gasSpeed, feeText: feeText,
          isLoading: loadingQuote || gasLimit == nil, isSponsored: review?.isSponsored == true)
        Rectangle().fill(RColor.separatorTertiary).frame(width: 1, height: 32)
        FundingHoldButton(label: label, accent: perpsGreen,
          disabled: rawAmount == nil || quote == nil || quotedKey != quoteKey || gasSuggestions == nil || processing) {
          guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
          Task { await deposit() }
        }
      }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8).frame(height: 76)
    }
    .background(perpsBackground.ignoresSafeArea())
    .watchingModeAlert(inSheet: true)
    .task(id: app.assetStore.userAssets?.count) {
      if selected == nil {
        selected = assets.filter(\.isNativeAsset).max { $0.nativeValue < $1.nativeValue } ?? assets.max { $0.nativeValue < $1.nativeValue }
        setProgress(progress)
      }
    }
    .task(id: quoteKey) { await refreshQuote() }
    .task(id: "\(app.account?.address ?? "")|\(selected?.chainId ?? 0)") { await refreshGas() }
    .onChange(of: gasSpeed) { _, _ in if lastInteractionWasSlider { setProgress(progress) } }
    .onChange(of: app.account?.address) { _, _ in
      selected = nil
      quote = nil
      review = nil
      gasSuggestions = nil
      gasLimit = nil
      selected = assets.filter(\.isNativeAsset).max { $0.nativeValue < $1.nativeValue } ?? assets.max { $0.nativeValue < $1.nativeValue }
      setProgress(25)
    }
    .alert(L.t("perps.deposit.confirm_button_error_text"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .accessibilityIdentifier("deposit-screen")
  }

  private var assetColor: Color { FundingAssetColor.assetColor(hex: selected?.primaryColor, dark: colorScheme == .dark) }

  private func setProgress(_ next: Double) {
    progress = min(100, max(0, next))
    guard let selected else { amount = "0"; nativeAmount = "0"; isAtMax = false; return }
    lastInteractionWasSlider = true
    let result = FundingDepositAmount.amountFromProgress(progress, balance: maxSwappable,
      price: Decimal(selected.priceUSD ?? 0), decimals: selected.decimals)
    isAtMax = result.trueBalance != nil
    amount = result.amount
    nativeAmount = result.native
  }

  private func type(_ key: String) {
    guard let selected else { return }
    var next = enteringNative ? nativeAmount : amount
    let decimals = enteringNative ? 2 : selected.decimals
    switch key {
    case "delete": next = next.count > 1 ? String(next.dropLast()) : "0"
    case ".":
      guard decimals > 0, !next.contains(".") else { return }
      next += "."
    default: next = next == "0" ? key : next + key
    }
    if key != "delete", let point = next.firstIndex(of: "."),
       next.distance(from: point, to: next.endIndex) - 1 > decimals { return }
    let value = FundingDepositAmount.parse(next)
    let price = Decimal(selected.priceUSD ?? 0)
    if enteringNative {
      nativeAmount = next
      amount = price > 0 ? FundingDepositAmount.fixed(value / price, places: selected.decimals, mode: .down, trimmed: true) : "0"
    } else {
      amount = next
      nativeAmount = FundingDepositAmount.fixed(value * price, places: 2, mode: .plain)
    }
    lastInteractionWasSlider = false
    isAtMax = false
    progress = FundingDepositAmount.progress(amount: FundingDepositAmount.parse(amount), balance: maxSwappable)
  }

  @MainActor private func refreshGas() async {
    guard let chainID = selected?.chainId else { return }
    gasLimit = GasPolicy.defaultSwapLimit(chainID: chainID)
    nativePrice = app.assetStore.nativeAssetPrice(chainId: chainID)
    while !Task.isCancelled {
      do {
        let suggestions = try await GasSuggestions.fetch(chainID: chainID)
        guard !Task.isCancelled, selected?.chainId == chainID else { return }
        gasSuggestions = suggestions
        if lastInteractionWasSlider { setProgress(progress) }
      } catch {
        guard !Task.isCancelled else { return }
        Log.warn("[perps] deposit gas unavailable: \(error.localizedDescription)")
      }
      if nativePrice == nil { nativePrice = await GasNativePrice.fetch(chainID: chainID) }
      // RN createDepositGasStores.ts:97 uses a 12-second gas staleness window.
      do { try await Task.sleep(for: .seconds(12)) } catch { return }
    }
  }

  @MainActor private func refreshQuote() async {
    quote = nil
    quotedKey = nil
    quoteFailed = false
    guard let account = app.account, let selected, let rawAmount else { return }
    let requestedKey = quoteKey
    loadingQuote = true
    defer { loadingQuote = false }
    // RN useSwapInputsController.ts:636-641 debounces quote fetches by 300 ms.
    do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
    while !Task.isCancelled {
      do {
        let result = try await PerpsDepositExecution().quote(account: account, chainID: selected.chainId,
          sellToken: selected.isNativeAsset ? PerpsDepositExecution.hypercoreUSDC : selected.address,
          sellAmount: rawAmount, currency: NativeCurrency.selected.code)
        guard !Task.isCancelled, quoteKey == requestedKey else { return }
        let limit = await PerpsDepositExecution().gasLimit(result)
        guard !Task.isCancelled, quoteKey == requestedKey else { return }
        // src/systems/funding/hooks/useDepositHandler.ts:482-490 falls back when sponsored calls are unavailable.
        let prepared = try? await PerpsDepositExecution().prepare(result, account: account, remoteConfig: remoteConfig,
          sponsor: remoteConfig.bool("sponsored_perps_deposits_enabled"))
        guard !Task.isCancelled, quoteKey == requestedKey else { return }
        gasLimit = limit
        if lastInteractionWasSlider && isAtMax { setProgress(progress) }
        review = prepared
        quote = result
        quotedKey = requestedKey
        quoteFailed = false
      } catch {
        guard !Task.isCancelled else { return }
        quoteFailed = true
        quote = nil
        quotedKey = nil
      }
      loadingQuote = false
      // RN createDepositQuoteStore.ts:53 uses a 15-second quote staleness window.
      do { try await Task.sleep(for: .seconds(15)) } catch { return }
    }
  }

  @MainActor private func deposit() async {
    guard !processing, let account = app.account, !account.isReadOnly, let selected, let quote, quotedKey == quoteKey,
          let rawAmount, let gasSuggestions, let gasLimit, gasLimit > 0 else { return }
    processing = true
    defer { processing = false }
    do {
      let service = PerpsDepositExecution()
      let review: PerpsDepositExecution.Review
      if let prepared = self.review { review = prepared }
      else {
        review = try await service.prepare(quote, account: account, remoteConfig: remoteConfig,
          sponsor: remoteConfig.bool("sponsored_perps_deposits_enabled"))
      }
      guard app.account?.address == account.address, self.selected?.id == selected.id, self.rawAmount == rawAmount else { return }
      let result = try await service.execute(review, account: account, remoteConfig: remoteConfig, fee: gasSuggestions.fee(gasSpeed), gasLimit: UInt64(gasLimit))
      self.quote = nil
      dismiss()
      let store = store
      let config = remoteConfig
      Task {
        do {
          switch result {
          case .wallet(let hash):
            guard let network = TransferNetwork.broadcasting(chainId: selected.chainId) else { return }
            try await SwapSigner.waitForReceipt(hash, rpc: network.rpc)
          case .sponsored(let status):
            try await DelegationExecutionService(remoteConfig: config).waitForConfirmation(executionId: status.executionId)
          }
          // src/features/perps/depositConfig.ts:40-42 schedules refreshes at 1, 3 and 6 seconds.
          for delay in [1, 2, 3] {
            try await Task.sleep(for: .seconds(delay))
            await store.refresh(address: account.address)
          }
        } catch { Log.warn("[perps] deposit confirmation failed: \(error.localizedDescription)") }
      }
    } catch is CancellationError {
      return
    } catch { self.error = error.localizedDescription }
  }
}
