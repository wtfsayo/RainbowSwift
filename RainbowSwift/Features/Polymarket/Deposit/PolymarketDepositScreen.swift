// Port of src/features/polymarket/funding/screens/PolymarketDepositScreen.tsx -> systems/funding/components/DepositScreen.tsx
// Page (theme: accent #C55DE7, background dark #0C060D / light #F5F5F7)
// ├── SheetHandle, Navbar (account image, "Deposit")
// ├── DepositInputContainer (width screen−24, radius 40, border 2.5, padding 20/24)
// │   ├── DepositAmountInput: coin 40, asset name, balance badge, asset selector; separator;
// │   │   44pt amount + caret, secondary value toggle; separator; "Receive ~x USDC" row
// │   └── DepositTokenList overlay (SwapTokenList, sell side)
// ├── slider (78 high, width screen−40), number pad (209)
// └── footer (64): GasButton | separator | hold to deposit
//
// Presenting: `PolymarketDepositScreen { await store.loadWallet(owner: ...) }` in a full-height sheet. `refreshBalance` is the
// RN `refetchPolymarketBalance` handler; it runs at +1s/+3s/+6s after the deposit confirms and once after the USDC.e wrap.
import SwiftUI

struct PolymarketDepositScreen: View {
  let refreshBalance: @MainActor () async -> Void

  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(RemoteConfigStore.self) private var remoteConfig
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @State private var flow = PolymarketDepositFlow()
  @State private var selectingAsset = false

  private var dark: Bool { colorScheme == .dark }
  private var accent: Color { PolymarketDepositConfig.accent }
  private var background: Color { dark ? PolymarketDepositConfig.backgroundDark : PolymarketDepositConfig.backgroundLight }
  private var assetColor: Color { PolymarketDepositColor.assetColor(hex: flow.asset?.primaryColor, dark: dark) }
  private var owner: String? { app.account?.address }

  /// Identity of the quote inputs (createDepositQuoteStore params).
  private var quoteKey: String {
    "\(flow.asset?.id ?? "")|\(flow.amount)|\(flow.recipient?.address ?? "")|\(owner ?? "")"
  }

  var body: some View {
    VStack(spacing: 0) {
      Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5).padding(.top, 8)
      navbar
      if selectingAsset {
        tokenList
      } else {
        inputCard
        Spacer(minLength: 0).frame(height: 4)
        PolymarketDepositSlider(
          progress: flow.sliderProgress, hasBalance: flow.maxSwappable > 0, icon: flow.asset?.iconURL, symbol: flow.asset?.symbol ?? "",
          color: assetColor, onChange: { flow.applySlider($0) }, onMax: { flow.pressMax() })
        PolymarketDepositNumberPad { flow.type($0) }
        footer
      }
    }
    .background(background.ignoresSafeArea())
    .rainbowAccentColor(accent)
    .watchingModeAlert(inSheet: true)
    .alert(flow.alert?.title ?? "", isPresented: Binding(get: { flow.alert != nil }, set: { if !$0 { flow.alert = nil } }), presenting: flow.alert) { _ in
      Button(L.t("button.close"), role: .cancel) {}
    } message: { content in
      Text(content.message)
    }
    .task(id: app.userAssets?.count) { flow.configureInitialAsset(from: app.userAssets) }
    .task(id: owner) { await flow.loadRecipient(owner: owner) }
    .onChange(of: owner) { _, _ in flow.resetForAccountChange() }
    .task(id: flow.asset?.chainId) { await flow.refreshGas(app: app) }
    .task(id: quoteKey) { await flow.refreshQuote(owner: owner) }
    .task(id: "\(flow.asset?.id ?? "")|\(flow.quoteUpdatedAt?.timeIntervalSince1970 ?? 0)") { await flow.refreshGasLimit(owner: owner) }
    .task(id: "\(quoteKey)|\(flow.quoteUpdatedAt?.timeIntervalSince1970 ?? 0)") {
      await flow.refreshSponsored(app: app, remoteConfig: remoteConfig)
    }
    .accessibilityIdentifier("deposit-screen")
  }

  // MARK: Navbar

  private var navbar: some View {
    HStack {
      if let account = app.account {
        Text(account.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
          .background(account.accentColor.opacity(0.25), in: Circle())
          .accessibilityLabel(account.displayName)
      } else {
        Color.clear.frame(width: 36, height: 36)
      }
      Spacer()
      RText(L.t("perps.deposit.title"), .title20, weight: .heavy)
      Spacer()
      Color.clear.frame(width: 36, height: 36)
    }
    .padding(.horizontal, 20).padding(.vertical, 8)
  }

  // MARK: Input card

  private var cardBackground: Color {
    dark ? assetColor.opacity(0.08) : Color.white.opacity(0.8)
  }

  private var cardStroke: Color {
    // ETH's dark color maps to its accent in DepositInputContainer; other assets use their own color.
    dark ? assetColor.opacity(0.06) : Color.white
  }

  private var inputCard: some View {
    VStack(spacing: 20) {
      assetHeader
      Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
      amountInput
      if flow.asset != nil {
        Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
        receiveRow
      }
    }
    .padding(.horizontal, 20 - 2.5).padding(.top, 20 - 2.5).padding(.bottom, 24 - 2.5)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(cardBackground, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).strokeBorder(cardStroke, lineWidth: 2.5))
    .shadow(color: dark ? .clear : assetColor.opacity(0.1), radius: 9, x: 0, y: 6)
    .padding(.horizontal, 12)
  }

  /// DepositAmountInput header: coin icon, name, balance badge, source selector.
  private var assetHeader: some View {
    HStack(spacing: 10) {
      if let asset = flow.asset {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, size: 40, chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
      } else {
        Color.clear.frame(width: 40, height: 40)
      }
      VStack(alignment: .leading, spacing: 12) {
        RText(flow.asset?.name ?? "", .body17, weight: .bold, color: assetColor, numberOfLines: 1)
        let hasBalance = (flow.asset?.amount ?? 0) > 0
        RText(hasBalance ? (flow.asset?.balanceDisplay ?? "") : L.t("perps.deposit.no_balance"), .caption13, weight: .bold,
              token: .labelQuaternary, numberOfLines: 1)
          .padding(.horizontal, 5).frame(height: 20)
          .overlay(RoundedRectangle(cornerRadius: 8.5).stroke(RColor.separator, lineWidth: 1))
      }
      Spacer(minLength: 0)
      if let asset = flow.asset {
        Button {
          withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectingAsset = true }
        } label: {
          HStack(spacing: 5) {
            RText(asset.symbol, .sub15, weight: .heavy, color: assetColor, numberOfLines: 1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .heavy)).foregroundStyle(assetColor)
          }
          .padding(.horizontal, 12).frame(height: 36)
          .background(assetColor.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.pressAnimation())
        .padding(.leading, 20 - 10)
        .accessibilityIdentifier("deposit-asset-selector")
      }
    }
  }

  /// 44pt primary value with caret and the secondary (native / asset) value toggle.
  private var amountInput: some View {
    VStack(spacing: 16) {
      Spacer(minLength: 0)
      HStack(spacing: 0) {
        RText(flow.primaryText, .balance, weight: .heavy, color: assetColor, numberOfLines: 1, align: .center)
          .minimumScaleFactor(0.5).monospacedDigit()
        if flow.asset != nil { PolymarketDepositCaret(color: assetColor, value: flow.primaryText) }
      }
      Button {
        flow.toggleField()
      } label: {
        HStack(spacing: 4) {
          if flow.field == .native, let asset = flow.asset {
            RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, size: 16)
          }
          RText(flow.secondaryText, .body17, weight: .bold, token: .labelSecondary, numberOfLines: 1).monospacedDigit()
          Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .heavy)).foregroundStyle(assetColor).frame(width: 20)
        }
        .frame(minWidth: 0).padding(.horizontal, 16).padding(.vertical, 8)
      }
      .buttonStyle(.pressAnimation(scaleTo: 0.88))
      .disabled(flow.asset == nil)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .opacity(flow.asset == nil ? 0.3 : 1)
  }

  /// QuoteOutput: error text, or `[USDC icon] Receive ~12.34 USDC`.
  private var receiveRow: some View {
    HStack(spacing: 6) {
      switch flow.status {
      case .error:
        RText(L.t("perps.deposit.quote_error"), .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
      case .insufficientBalance:
        RText(L.t("perps.deposit.insufficient_balance"), .sub15, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
      case .zeroAmount:
        RText(L.t("perps.deposit.zero_amount_error"), .sub15, weight: .bold, token: .labelQuaternary, numberOfLines: 1)
      case .pending, .success:
        if let icon = PolymarketDepositConfig.usdcIconURL {
          AsyncImage(url: icon) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
            .frame(width: 14, height: 14).clipShape(Circle())
        }
        RText(L.t("perps.deposit.receive") + " ", .sub15, weight: .bold, token: .labelQuaternary)
        if flow.status == .pending {
          RoundedRectangle(cornerRadius: 4).fill(RColor.fillTertiary).frame(width: 90, height: 15)
        } else {
          RText(flow.receiveAmountText ?? "", .sub15, weight: .bold, token: .labelTertiary, numberOfLines: 1)
        }
      }
    }
    .frame(height: 20)
    .accessibilityElement(children: .combine)
  }

  // MARK: Token list

  private var tokenList: some View {
    SwapTokenList(side: .sell, inputAsset: flow.asset, onCancel: {
      withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectingAsset = false }
    }) { selected in
      flow.select(selected)
      withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selectingAsset = false }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(cardBackground, in: RoundedRectangle(cornerRadius: 40, style: .continuous))
    .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).strokeBorder(cardStroke, lineWidth: 2.5))
    .padding(.horizontal, 12).padding(.bottom, 12)
  }

  // MARK: Footer

  private var submitLabel: String {
    switch flow.inputError {
    case .zeroAmount: return L.t("perps.deposit.confirm_button_zero_text")
    case .insufficientBalance: return L.t("perps.deposit.confirm_button_over_balance_text")
    default: break
    }
    if flow.status == .error || flow.status == .insufficientBalance { return L.t("perps.deposit.confirm_button_error_text") }
    if flow.isSubmitting { return L.t("perps.deposit.confirm_button_loading_text") }
    return L.t("perps.deposit.confirm_button_text")
  }

  private var submitDisabled: Bool {
    flow.isSubmitting || flow.inputError != nil || flow.plan == nil || flow.gasSuggestions == nil
  }

  private var feeLoading: Bool {
    if case .loading = flow.quote { return true }
    return flow.gasLimit == nil
  }

  private var footer: some View {
    HStack(spacing: 12) {
      PolymarketDepositGasButton(suggestions: flow.gasSuggestions, speed: $flow.gasSpeed, feeText: flow.estimatedFeeText,
                                  isLoading: feeLoading, isSponsored: flow.sponsoredReview != nil)
      Rectangle().fill(RColor.separatorTertiary).frame(width: 1, height: 32)
      PolymarketDepositHoldButton(label: submitLabel, accent: accent, disabled: submitDisabled) {
        guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
        Task {
          if await flow.submit(app: app, remoteConfig: remoteConfig, refreshBalance: refreshBalance) { dismiss() }
        }
      }
    }
    .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
    .frame(height: 64 + 12)
  }
}
