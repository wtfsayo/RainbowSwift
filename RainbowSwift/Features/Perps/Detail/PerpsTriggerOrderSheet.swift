// Port of src/features/perps/screens/CreateTriggerOrderBottomSheet.tsx
import SwiftUI

struct PerpsTriggerOrderSheet: View {
  let market: PerpsMarket
  let position: PerpsClearinghouse.PositionEntry.Position
  let takeProfit: Bool
  @Environment(AppModel.self) private var app
  @Environment(PerpsStore.self) private var store
  @Environment(\.panModalDismiss) private var dismiss
  @Environment(\.panModalBottomInset) private var bottomInset
  @Environment(\.colorScheme) private var colorScheme
  @State private var price = ""
  @State private var processing = false
  @State private var error: String?

  private var isLong: Bool { (Decimal(string: position.szi) ?? 0) > 0 }
  private var valid: Bool {
    guard !processing, app.account?.isReadOnly == false,
          let target = Decimal(string: price, locale: Locale(identifier: "en_US_POSIX")), target > 0,
          let current = Decimal(string: market.price), current > 0 else { return false }
    let above = target > current
    guard isLong ? (takeProfit ? above : !above) : (takeProfit ? !above : above) else { return false }
    if !takeProfit, let liquidation = position.liquidationPx.flatMap({ Decimal(string: $0) }), liquidation > 0 {
      return isLong ? target > liquidation : target < liquidation
    }
    return true
  }
  private var target: Decimal { Decimal(string: price, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
  private var current: Decimal { Decimal(string: market.price) ?? 0 }
  private var shouldBeAbove: Bool { isLong == takeProfit }
  private var projected: Decimal? {
    guard valid, let entry = position.entryPx.flatMap({ Decimal(string: $0) }) else { return nil }
    return abs(target - entry) * abs(Decimal(string: position.szi) ?? 0) * (takeProfit ? 1 : -1)
  }
  private var validationMessage: String {
    if !takeProfit, let liquidation = position.liquidationPx.flatMap({ Decimal(string: $0) }), liquidation > 0,
       isLong ? target <= liquidation : target >= liquidation {
      return "\(L.t("perps.trigger_orders.must_be")) \(L.t(isLong ? "perps.trigger_orders.above" : "perps.trigger_orders.below")) \(L.t("perps.common.liq_price")) (\(AmountFormatting.nativeDisplay(liquidation)))"
    }
    return "\(L.t("perps.trigger_orders.must_be")) \(L.t(shouldBeAbove ? "perps.trigger_orders.above" : "perps.trigger_orders.below")) \(AmountFormatting.nativeDisplay(current))"
  }

  private func formatInput(_ text: String) -> String {
    let cleaned = text.filter { $0 == "." || ($0 >= "0" && $0 <= "9") }
    guard !cleaned.isEmpty else { return "" }
    let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
    let integer = String(parts[0].drop(while: { $0 == "0" }))
    let whole = integer.isEmpty ? "0" : integer
    guard parts.count > 1 else { return whole }
    var decimals = String(parts.dropFirst().joined().prefix(max(0, 6 - market.asset.szDecimals)))
    if !decimals.allSatisfy({ $0 == "0" }) {
      if whole != "0" {
        if whole.count >= 5 { return whole }
        decimals = String(decimals.prefix(5 - whole.count))
      } else {
        let zeros = decimals.prefix(while: { $0 == "0" }).count
        decimals = String(decimals.prefix(zeros + 5))
      }
    }
    return whole + "." + decimals
  }

  private func differentialLabel(_ value: Decimal) -> String {
    var number = NSDecimalNumber(decimal: value).doubleValue
    var suffix = ""
    for (threshold, abbreviation) in [(1e12, "t"), (1e9, "b"), (1e6, "m"), (1e3, "k")] {
      if number >= threshold {
        number /= threshold
        suffix = abbreviation
        break
      }
    }
    return (value > 0 ? "+" : "") + String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), number) + suffix + "%"
  }

  var body: some View {
    VStack(spacing: 0) {
    VStack(spacing: 24) {
      HStack {
        RText(L.t(takeProfit ? "perps.trigger_orders.take_profit" : "perps.trigger_orders.stop_loss"), .title20, weight: .heavy)
        Spacer()
        VStack(alignment: .trailing, spacing: 12) {
          RText(L.t("perps.common.current_price"), .sub15, weight: .bold, token: .labelQuaternary)
          HStack(spacing: 4) {
            RainbowCoinIcon(icon: market.metadata?.iconUrl.flatMap(URL.init(string:)), symbol: market.symbol, size: 14)
            RText(AmountFormatting.nativeDisplay(current), .sub15, weight: .heavy, token: .labelSecondary)
          }
        }
      }.padding(.horizontal, 12)
      HStack {
        RText(L.t("perps.trigger_orders.price"), .title20, weight: .heavy, color: perpsGreen)
        Spacer()
        TextField("$0", text: $price).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 30)).foregroundStyle(perpsGreen)
          .onChange(of: price) { _, value in
            let formatted = formatInput(value)
            if price != formatted { price = formatted }
          }
      }.padding(.horizontal, 20).frame(height: 66).background(perpsGreen.opacity(0.08), in: RoundedRectangle(cornerRadius: 28))
      if current > 0 {
        let differential = (target - current) / current * 100
        HStack {
          RText(valid ? differentialLabel(differential) : "⚠", .sub15, weight: .bold, color: valid ? (differential > 0 ? RColor.positive : RColor.negative) : RColor.negative)
          RText(valid ? "\(L.t(shouldBeAbove ? "perps.trigger_orders.above" : "perps.trigger_orders.below")) \(L.t("perps.common.current_price").lowercased())" : validationMessage, .sub15, weight: .bold, token: .labelTertiary)
          Spacer()
        }
      }
      HStack {
        RText(L.t(takeProfit ? "perps.trigger_orders.projected_profit" : "perps.trigger_orders.projected_loss"), .body17, token: .labelSecondary)
        Spacer()
        RText(projected.map { AmountFormatting.nativeDisplay($0) } ?? "-", .body17, weight: .semibold)
      }.padding(12).background(perpsGreen.opacity(0.03), in: RoundedRectangle(cornerRadius: 14))
      HStack {
        Button(L.t("button.cancel")) { dismiss() }.frame(maxWidth: .infinity)
        Button(L.t(processing ? "perps.trigger_orders.adding" : "perps.trigger_orders.add")) { Task { await submit() } }.disabled(!valid).frame(maxWidth: .infinity)
      }
    }.padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 20).frame(height: 360, alignment: .top)
      .background(colorScheme == .dark ? Color(uiColor: UIColor(rnHex: 0x191A1C)) : .white, in: RoundedRectangle(cornerRadius: 42))
      .overlay(alignment: .top) { Capsule().fill(Color.primary.opacity(0.3)).frame(width: 36, height: 5).padding(.top, 14) }
      .padding(.horizontal, 8)
      Color.clear.frame(height: max(8, bottomInset))
    }
      .onAppear {
        guard price.isEmpty, current > 0 else { return }
        var initial = current * (shouldBeAbove ? Decimal(string: "1.05")! : Decimal(string: "0.95")!)
        if !takeProfit, let liquidation = position.liquidationPx.flatMap({ Decimal(string: $0) }), liquidation > 0 {
          let buffer = liquidation * (isLong ? Decimal(string: "1.1")! : Decimal(string: "0.9")!)
          if isLong ? initial < buffer : initial > buffer { initial = (current + liquidation) / 2 }
        }
        price = formatInput(AmountFormatting.plainString(initial))
      }
      .alert(L.t("perps.common.error_submitting_order"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
        Button("OK", role: .cancel) { error = nil }
      } message: { Text(error ?? "") }
  }

  @MainActor private func submit() async {
    guard valid, let account = app.account else { return }
    processing = true
    defer { processing = false }
    do {
      try await HyperliquidExchangeClient.shared.createTrigger(market: market, positionIsLong: isLong, triggerPrice: price, takeProfit: takeProfit, address: account.address)
      try await store.refreshOrders(address: account.address)
      dismiss()
    } catch { self.error = error.localizedDescription }
  }
}
