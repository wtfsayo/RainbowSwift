// Port of src/features/perps/screens/perps-deposit-withdraw-screen/PerpsWithdrawalScreen.tsx
// and src/systems/funding/hooks/useWithdrawalHandler.ts.
import SwiftUI

struct PerpsWithdrawalScreen: View {
  @Environment(AppModel.self) private var app
  @Environment(AppRouter.self) private var router
  @Environment(PerpsStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.colorScheme) private var colorScheme
  @State private var amount = "0"
  @State private var progress = 25.0
  @State private var isAtMax = false
  @State private var processing = false
  @State private var error: String?

  private var value: Decimal { Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
  private var effectiveAmount: Decimal { isAtMax ? (store.availableBalance ?? 0) : value }
  private var valid: Bool {
    guard !processing, let balance = store.availableBalance else { return false }
    return effectiveAmount > 0 && effectiveAmount <= balance
  }
  private var label: String {
    if effectiveAmount == 0 { return L.t("perps.withdraw.confirm_button_zero_text") }
    if let balance = store.availableBalance, effectiveAmount > balance { return L.t("perps.withdraw.confirm_button_over_balance_text") }
    return L.t(processing ? "perps.withdraw.confirm_button_loading_text" : "perps.withdraw.confirm_button_text")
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
        RText(L.t("perps.withdraw.title"), .title20, weight: .heavy)
        Spacer()
        Color.clear.frame(width: 36, height: 36)
      }.padding(.horizontal, 20).padding(.vertical, 8)
      }.padding(.top, topInset + 4).panModalDragRegion()
      Group {
        if let balance = store.availableBalance {
          (Text("$" + FundingWithdrawalAmount.addCommas(FundingWithdrawalAmount.fixed(balance, places: 2))).foregroundColor(RColor.labelTertiary)
           + Text(L.t("perps.withdraw.available_balance_suffix")).foregroundColor(RColor.labelQuaternary))
            .font(.custom(RainbowWeight.bold.rawValue, size: 15))
        } else {
          RoundedRectangle(cornerRadius: 6).fill(RColor.fillTertiary).frame(width: 150, height: 15)
        }
      }.frame(height: 20).offset(y: -10)
      VStack {
        Spacer(minLength: 0)
        if store.availableBalance == nil {
          RoundedRectangle(cornerRadius: 8).fill(RColor.fillTertiary).frame(width: 180, height: 44)
        } else {
          HStack(spacing: 2) {
            RText("$" + FundingWithdrawalAmount.addCommas(amount), .balance, weight: .heavy, color: perpsGreen, numberOfLines: 1, align: .center)
              .minimumScaleFactor(0.5).monospacedDigit()
            FundingCaret(color: perpsGreen, value: amount)
          }.padding(.horizontal, 20)
        }
        Spacer(minLength: 0)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityIdentifier("withdrawal-input")
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 6) {
          Image(systemName: "info.circle.fill").foregroundStyle(perpsGreen)
          (Text(L.t("perps.withdraw.info_card_title_prefix")).foregroundColor(RColor.labelQuaternary)
           + Text(L.t("perps.withdraw.info_card_title_suffix")).foregroundColor(RColor.labelTertiary))
            .font(.custom(RainbowWeight.bold.rawValue, size: 15))
        }
        RText(L.t("perps.withdraw.info_card_subtitle"), .caption13, weight: .semibold, token: .labelQuaternary)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(20)
      .background(RColor.fillTertiary.opacity(colorScheme == .dark ? 0.025 : 1), in: RoundedRectangle(cornerRadius: 24))
      .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(RColor.separatorSecondary, lineWidth: 1))
      .padding(.horizontal, 20).padding(.bottom, 10)
      FundingWithdrawalSlider(progress: progress, accent: perpsGreen, iconURL: FundingAssets.usdcIconURL,
        onChange: { setProgress($0) }, onMax: { setProgress(100) })
      FundingNumberPad { type($0) }
      FundingHoldButton(label: label, accent: perpsGreen, disabled: !valid) {
        guard router.allowsWalletAction(inSheet: true, isReadOnly: app.account?.isReadOnly) else { return }
        Task { await withdraw() }
      }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8).frame(height: 76)
    }
    .background(perpsBackground.ignoresSafeArea())
    .watchingModeAlert(inSheet: true)
    .onAppear { setProgress(progress) }
    .onChange(of: store.availableBalance) { _, _ in setProgress(progress) }
    .alert("Error Withdrawing", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
      Button("OK", role: .cancel) { error = nil }
    } message: { Text(error ?? "") }
    .accessibilityIdentifier("withdrawal-screen")
  }

  private func setProgress(_ next: Double) {
    progress = min(100, max(0, next))
    let result = FundingWithdrawalAmount.valueFromProgress(progress, balance: store.availableBalance ?? 0)
    amount = result.amount
    isAtMax = result.isMax
  }

  private func type(_ key: String) {
    var next = amount
    switch key {
    case "delete": next = next.count > 1 ? String(next.dropLast()) : "0"
    case ".":
      guard !next.contains(".") else { return }
      next += "."
    default: next = next == "0" ? key : next + key
    }
    if key != "delete", let point = next.firstIndex(of: "."), next.distance(from: point, to: next.endIndex) - 1 > 2 { return }
    amount = next
    isAtMax = false
    progress = FundingWithdrawalAmount.progress(amount: next, balance: store.availableBalance ?? 0)
  }

  @MainActor private func withdraw() async {
    guard valid, let account = app.account, !account.isReadOnly else { return }
    let submitted = AmountFormatting.plainString(effectiveAmount)
    processing = true
    defer { processing = false }
    do {
      try await HyperliquidExchangeClient.shared.withdraw(amount: submitted, address: account.address)
      dismiss()
      let store = store
      Task {
        // src/features/perps/withdrawalConfig.ts:34-36 schedules refreshes at 1, 3 and 6 seconds.
        for delay in [1, 2, 3] {
          do { try await Task.sleep(for: .seconds(delay)) } catch { return }
          await store.refresh(address: account.address)
        }
      }
    } catch is CancellationError {
      return
    } catch { self.error = error.localizedDescription }
  }
}
