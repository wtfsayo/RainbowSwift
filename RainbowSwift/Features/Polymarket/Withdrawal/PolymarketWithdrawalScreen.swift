// Port of src/features/polymarket/funding/screens/PolymarketWithdrawalScreen.tsx
// -> systems/funding/components/WithdrawalScreen.tsx
// Page (theme: accent #C55DE7, background dark #0C060D / light #F5F5F7)
// ├── SheetHandle, Navbar (account image, "Withdraw")
// ├── "$1,234.56 Available" (15pt bold, labelTertiary / labelQuaternary suffix)
// ├── centered group (gap 20): 44pt amount + caret, chain selector button (USDC networks)
// ├── slider (78 high, width screen−40), number pad (209)
// └── footer (64): hold to withdraw
//
// Presenting: `PolymarketWithdrawalScreen(refreshBalance:)` in a full-height sheet. The screen reads the proxy wallet's pUSD + USDC.e
// balance itself. `refreshBalance` is RN's `refetchPolymarketBalance`; it runs once the relayer transaction has settled
// (executor `waitForConfirmation`), after the sheet has dismissed.
import SwiftUI

struct PolymarketWithdrawalScreen: View {
  let refreshBalance: @MainActor (String) async -> Void

  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @State private var flow = PolymarketWithdrawalFlow()
  @State private var selectingChain = false

  init(refreshBalance: @escaping @MainActor (String) async -> Void) {
    self.refreshBalance = refreshBalance
  }

  private var dark: Bool { colorScheme == .dark }
  private var accent: Color { Color(hex: PolymarketWithdrawalConfig.accentHex) }
  private var background: Color {
    Color(hex: dark ? PolymarketWithdrawalConfig.backgroundDarkHex : PolymarketWithdrawalConfig.backgroundLightHex)
  }
  private var owner: String? { app.account?.address }
  private var isBalanceLoading: Bool { flow.balance == nil }

  /// Identity of the quote inputs (createWithdrawalQuoteStore params).
  private var quoteKey: String {
    "\(flow.wallet?.address ?? "")|\(flow.effectiveAmountText)|\(flow.selectedChainID)|\(flow.buyToken ?? "")|\(owner ?? "")|\(flow.balanceText ?? "")"
  }

  var body: some View {
    VStack(spacing: 0) {
      Capsule().fill(RColor.labelQuaternary).frame(width: 36, height: 5).padding(.top, 8)
      navbar
      balanceLabel
      VStack(spacing: 20) {
        Spacer(minLength: 0)
        amountInput
        PolymarketWithdrawalChainButton(network: flow.selectedNetwork, accent: accent) {
          guard !flow.availableNetworks.isEmpty else { return }
          selectingChain = true
        }
        Spacer(minLength: 0)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      PolymarketWithdrawalSlider(
        progress: flow.sliderProgress, accent: accent, iconURL: PolymarketWithdrawalConfig.usdcIconURL,
        onChange: { flow.applySlider($0) }, onMax: { flow.pressMax() })
      PolymarketDepositNumberPad { flow.type($0) }
      footer
    }
    .background(background.ignoresSafeArea())
    .rainbowAccentColor(accent)
    .watchingModeAlert(inSheet: true)
    .alert(flow.alert?.title ?? "", isPresented: Binding(get: { flow.alert != nil }, set: { if !$0 { flow.alert = nil } }), presenting: flow.alert) { _ in
      Button(L.t("button.close"), role: .cancel) {}
    } message: { content in
      Text(content.message)
    }
    .sheet(isPresented: $selectingChain) {
      PolymarketWithdrawalNetworkPicker(networks: flow.availableNetworks, selected: flow.selectedChainID) { chainID in
        flow.selectChain(chainID)
        selectingChain = false
      }
      .presentationDetents([.medium, .large])
    }
    .task(id: owner) { await flow.loadWallet(owner: owner) }
    .task(id: flow.wallet?.address) { await flow.refreshBalance() }
    .task { await flow.loadTokens() }
    .task { await flow.loadNetworks() }
    .task(id: quoteKey) { await flow.refreshQuote(owner: owner) }
    .onChange(of: owner) { _, _ in flow.resetForAccountChange() }
    .accessibilityIdentifier("withdrawal-screen")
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
      RText(L.t("perps.withdraw.title"), .title20, weight: .heavy)
      Spacer()
      Color.clear.frame(width: 36, height: 36)
    }
    .padding(.horizontal, 20).padding(.vertical, 8)
  }

  // MARK: Balance

  private var balanceLabel: some View {
    Group {
      if let formatted = flow.formattedBalance {
        (Text(formatted).foregroundColor(RColor.labelTertiary)
          + Text(L.t("perps.withdraw.available_balance_suffix")).foregroundColor(RColor.labelQuaternary))
          .font(.custom(RainbowWeight.bold.rawValue, size: 15))
      } else {
        RoundedRectangle(cornerRadius: 6).fill(RColor.fillTertiary).frame(width: 150, height: 15)
      }
    }
    .frame(height: 20)
    .offset(y: -10)
    .accessibilityElement(children: .combine)
  }

  // MARK: Amount

  /// WithdrawalInputSection: 44pt heavy amount in the accent color with the caret.
  private var amountInput: some View {
    Group {
      if isBalanceLoading {
        RoundedRectangle(cornerRadius: 8).fill(RColor.fillTertiary).frame(width: 180, height: 44)
      } else {
        HStack(spacing: 2) {
          RText(flow.formattedAmount, .balance, weight: .heavy, color: accent, numberOfLines: 1, align: .center)
            .minimumScaleFactor(0.5).monospacedDigit()
          PolymarketDepositCaret(color: accent, value: flow.formattedAmount)
        }
      }
    }
    .padding(.horizontal, 20)
    .accessibilityIdentifier("withdrawal-input")
  }

  // MARK: Footer

  private var submitLabel: String {
    switch flow.inputError {
    case .zero: return L.t("perps.withdraw.confirm_button_zero_text")
    case .overBalance: return L.t("perps.withdraw.confirm_button_over_balance_text")
    case nil: break
    }
    if flow.isSubmitting { return L.t("perps.withdraw.confirm_button_loading_text") }
    return L.t("perps.withdraw.confirm_button_text")
  }

  private var submitDisabled: Bool {
    isBalanceLoading || flow.inputError != nil || flow.isSubmitting
  }

  private var footer: some View {
    HStack(spacing: 12) {
      PolymarketDepositHoldButton(label: submitLabel, accent: accent, disabled: submitDisabled) {
        guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
        Task {
          if await flow.submit(owner: owner, refreshBalance: refreshBalance) { dismiss() }
        }
      }
    }
    .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
    .frame(height: 64 + 12)
  }
}
