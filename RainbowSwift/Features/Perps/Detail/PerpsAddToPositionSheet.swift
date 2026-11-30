// Port of src/features/perps/screens/perps-add-to-position-sheet/PerpsAddToPositionSheet.tsx
import SwiftUI

struct PerpsAddToPositionSheet: View {
  let market: PerpsMarket
  let position: PerpsClearinghouse.PositionEntry.Position
  @Environment(AppModel.self) private var app
  @Environment(PerpsStore.self) private var store
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.colorScheme) private var colorScheme
  @State private var amount = ""
  @State private var processing = false
  @State private var error: String?

  private var value: Decimal? { Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) }
  private var valid: Bool { (value ?? 0) > 0 }

  private var liquidation: Decimal? {
    guard let value, let marketPrice = Decimal(string: market.price), marketPrice > 0,
          let entry = position.entryPx.flatMap({ Decimal(string: $0) }),
          let oldSize = Decimal(string: position.szi), let margin = Decimal(string: position.marginUsed) else { return nil }
    let addedNotional = value * Decimal(position.leverage.value)
    let totalSize = abs(oldSize) + addedNotional / marketPrice
    guard totalSize > 0 else { return nil }
    let weightedEntry = (abs(oldSize) * entry + addedNotional) / totalSize
    return PerpsRules.liquidationPrice(market: market, margin: margin + value, entry: weightedEntry,
      leverage: position.leverage.value, isLong: oldSize > 0)
  }

  var body: some View {
    VStack(spacing: 0) {
    VStack(spacing: 24) {
      RText(L.t("perps.add_to_position.title") + " · " + market.symbol, .title20, weight: .heavy)
      VStack(spacing: 20) {
        HStack {
          VStack(alignment: .leading, spacing: 12) {
            RText(L.t("perps.inputs.amount"), .title20, weight: .heavy, color: perpsGreen)
            // hyperliquidAccountStore.ts:54-62 treats missing account data as zero.
            RText(perpsFormatUSD(store.availableBalance ?? 0) + " " + L.t("perps.inputs.available"), .sub15, weight: .bold, token: .labelSecondary)
          }
          Spacer()
          TextField("$0", text: perpsAmountInput($amount)).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            .font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(perpsGreen)
        }
        let balance = store.availableBalance ?? 0
        PerpsSlider(value: Binding(
          get: { balance > 0 ? min(1, max(0, NSDecimalNumber(decimal: (value ?? 0) / balance).doubleValue)) : 0 },
          set: { fraction in
            var raw = balance * Decimal(fraction), rounded = Decimal()
            NSDecimalRound(&rounded, &raw, 2, .plain)
            amount = AmountFormatting.plainString(rounded)
          }
        ), enabled: balance > 0)
      }.padding(20).frame(height: 106).background(perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
      if let value, value > 0, let balance = store.availableBalance {
        let maximum = min(balance, PerpsRules.maxMargin(market: market, leverage: position.leverage.value) ?? balance)
        if value > maximum {
          RText("\(L.t("perps.inputs.maximum_amount_is")) \(perpsFormatUSD(maximum))", .sub15, weight: .bold, color: RColor.negative)
        } else if position.leverage.value > 0 {
          let minimum = PerpsRules.minimumNotional / Decimal(position.leverage.value)
          var raw = minimum, rounded = Decimal()
          let _ = NSDecimalRound(&rounded, &raw, 2, .up)
          if value < rounded {
            RText("\(L.t("perps.inputs.minimum_amount_is")) \(perpsFormatUSD(rounded))", .sub15, weight: .bold, color: RColor.negative)
          }
        }
      }
      if position.leverage.value == 1 {
        RText(L.t("perps.new_position.no_liquidation_risk"), .body17, token: .labelSecondary)
      } else if let liquidation {
        HStack {
          RText(L.t("perps.new_position.liquidated_at"), .body17, token: .labelSecondary)
          Spacer()
          RText(perpsAssetPrice(AmountFormatting.plainString(liquidation)), .body17, weight: .heavy)
        }
      }
      Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
      HStack {
        HStack(spacing: 12) {
          RText("􁎢", .sub15, weight: .medium, token: .labelSecondary)
          RText(L.t("perps.add_to_position.new_total"), .body17, weight: .medium, token: .labelSecondary)
        }
        Spacer()
        RText(perpsFormatUSD((Decimal(string: position.marginUsed) ?? 0) + (value ?? 0)), .body17, weight: .semibold, token: .labelSecondary)
      }
      .padding(12)
      .background(RColor.Perps.neutralSubtle, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(RForeground.buttonStroke.resolve(mode: colorScheme == .dark ? .dark : .light), lineWidth: 2))
      HStack(spacing: 12) {
        Button { dismiss() } label: {
          RText(L.t("perps.common.cancel"), .title20, weight: .bold, token: .labelTertiary)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(RColor.Perps.paleFill, in: Capsule())
            .overlay(Capsule().strokeBorder(RForeground.buttonStroke.resolve(mode: colorScheme == .dark ? .dark : .light), lineWidth: 2))
        }.buttonStyle(.pressAnimation())
        Button { Task { await submit() } } label: {
          RText(L.t(processing ? "perps.common.submitting" : "perps.common.add"), .title20, weight: .black, color: colorScheme == .dark ? .black : .white)
            .frame(maxWidth: .infinity).frame(height: 48).background(perpsGreen, in: Capsule())
        }.buttonStyle(.pressAnimation()).disabled(!valid || processing).opacity(!valid || processing ? 0.5 : 1)
      }.padding(.horizontal, -6)
    }.padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 20)
      .background(colorScheme == .dark ? RColor.Perps.sheetBackgroundUIKit : .white, in: RoundedRectangle(cornerRadius: 42))
      .overlay(alignment: .top) {
        Capsule().fill(Color.primary.opacity(0.3)).frame(width: 36, height: 5)
          .frame(maxWidth: .infinity).frame(height: 32, alignment: .top).padding(.top, 14).panModalDragRegion()
      }
      .padding(.horizontal, 8)
      Color.clear.frame(height: max(8, bottomInset))
    }
      .onAppear {
        guard amount.isEmpty, let balance = store.availableBalance else { return }
        var initial = min(balance, max(10, balance / 2)), rounded = Decimal()
        NSDecimalRound(&rounded, &initial, 2, .plain)
        amount = AmountFormatting.plainString(rounded)
      }
      .alert(L.t("perps.common.error_submitting_order"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        Button("OK", role: .cancel) { error = nil }
      } message: { Text(error ?? "") }
  }

  @MainActor private func submit() async {
    guard !processing, valid, let account = app.account else { return }
    processing = true
    defer { processing = false }
    do {
      try await HyperliquidExchangeClient.shared.openPosition(market: market, isLong: (Decimal(string: position.szi) ?? 0) > 0,
        margin: amount, leverage: position.leverage.value, address: account.address)
      await store.refresh(address: account.address)
      dismiss()
    } catch is CancellationError {
      return
    } catch { self.error = error.localizedDescription }
  }
}
