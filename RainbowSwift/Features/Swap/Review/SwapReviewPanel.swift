// Port of src/__swaps__/screens/Swap/components/ReviewPanel.tsx
// Review: horizontal inset 12; title 20 heavy, stack gap 24, title bottom 4.
// Rows: 15pt, icon width 16, icon-label gap 12, value right aligned.
// Network → minimum received / maximum sold → Rainbow fee → separator →
// slippage (16×20 controls, radius 8, value minWidth 60) → separator → gas.
import SwiftUI
import UIKit

struct SwapReviewPanel: View {
  let networkName: String
  let networkIcon: URL?
  let minimumOrMaximum: String
  let isInputBased: Bool
  let rainbowFeeAmount: String?
  let rainbowFeePercent: String?
  @Binding var slippageTenths: Int
  let gas: AnyView?
  @State private var showFeePercent = false
  @Environment(\.colorScheme) private var colorScheme

  private var valueColor: Color { colorScheme == .dark ? RColor.labelSecondary : RColor.label }

  var body: some View {
    VStack(spacing: 24) {
      RText(L.t("expanded_state.swap_details.review"), .title20, weight: .heavy).padding(.bottom, 4)
      VStack(spacing: 24) {
        row(L.t("settings.network"), icon: "network") {
          HStack(spacing: 6) {
            if let networkIcon {
              AsyncImage(url: networkIcon) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                .frame(width: 16, height: 16)
            }
            value(networkName.capitalized)
          }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review-panel-network-label")
        row(isInputBased ? L.t("expanded_state.swap_details_v2.minimum_received") : L.t("expanded_state.swap_details_v2.maximum_sold"), icon: "arrow.down") {
          value(minimumOrMaximum)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review-panel-min-received-or-max-sold-label")
        row(L.t("expanded_state.swap_details_v2.rainbow_fee"), icon: "percent") {
          Button {
            showFeePercent.toggle()
          } label: {
            value((showFeePercent ? rainbowFeePercent : rainbowFeeAmount) ?? L.t("swap.unknown"))
              .padding(12).contentShape(Rectangle())
          }.padding(-12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review-panel-rainbow-fee-label")
        separator
        SwapSlippageRow(slippageTenths: $slippageTenths)
        if let gas {
          separator
          gas
        }
      }
    }
    .padding(.horizontal, 12)
  }

  private var separator: some View { Rectangle().fill(RColor.separator.opacity(0.03)).frame(height: 1) }

  private func label(_ title: String, icon: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.system(size: 13, weight: .bold))
        .foregroundStyle(RColor.labelTertiary).frame(width: 16, height: 9)
      RText(title, .sub15, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
        .fixedSize(horizontal: true, vertical: false)
    }
  }

  private func value(_ text: String) -> some View {
    RText(text, .sub15, weight: .bold, color: valueColor, numberOfLines: 1, align: .trailing)
      .fixedSize(horizontal: true, vertical: false)
  }

  private func row<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
    HStack(spacing: 10) { label(title, icon: icon); Spacer(minLength: 0); content() }
      .frame(height: 10) // constants.ts:22 REVIEW_SHEET_ROW_HEIGHT
  }

}

// SettingsPanel.tsx:117–120 and ReviewPanel.tsx SlippageRow.
struct SwapSlippageRow: View {
  @Binding var slippageTenths: Int
  @State private var explanation: ExplainType?
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(spacing: 6) {
      HStack(spacing: 12) {
        Image(systemName: "stopwatch").font(.system(size: 13, weight: .bold))
          .rainbowForeground(.labelTertiary).frame(width: 16, height: 9)
        RText(L.t("exchange.slippage_tolerance"), .sub15, weight: .semibold, token: .labelTertiary)
          .fixedSize(horizontal: true, vertical: false)
      }
      Button { explanation = .slippage } label: {
        Image(systemName: "info.circle").font(.system(size: 13, weight: .semibold))
          .rainbowForeground(.labelTertiary).opacity(0.24).frame(width: 20, height: 32)
      }.buttonStyle(.pressAnimation(scaleTo: 0.8))
      Spacer(minLength: 0)
      stepButton("minus") { slippageTenths = max(5, slippageTenths - 5) }
      HStack(spacing: 1) {
        RText(String(format: "%.1f", Double(slippageTenths) / 10), .sub15, weight: .bold,
              color: colorScheme == .dark ? RColor.labelSecondary : RColor.label, numberOfLines: 1)
        RText("%", .sub15, weight: .bold, color: colorScheme == .dark ? RColor.labelSecondary : RColor.label)
      }
      .accessibilityElement(children: .contain)
      .frame(minWidth: 60)
      stepButton("plus") { slippageTenths += 5 }
    }
    .frame(height: 10) // ReviewPanel.tsx:154
    .explainSheet(item: $explanation)
  }

  private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 10, weight: .black))
        .rainbowForeground(.labelTertiary).frame(width: 20, height: 16)
        .rainbowBackground(.fillSecondary, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(RColor.separator.opacity(0.06), lineWidth: 1))
        .frame(width: 32, height: 44).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(icon == "plus" ? "Increase slippage" : "Decrease slippage")
      .accessibilityIdentifier(icon == "plus" ? "slippage-increment-button" : "slippage-decrement-button")
  }
}

// Source: useSwapWarning.ts; high loss >= 5%, severe loss >= 10%.
struct SwapPriceImpactWarning: View {
  let inputValue: Decimal
  let outputValue: Decimal

  private var loss: Decimal { inputValue - outputValue }
  private var impact: Decimal { inputValue > 0 ? loss / inputValue : 0 }

  var body: some View {
    if impact >= Decimal(string: "0.05")! {
      HStack(alignment: .top, spacing: 8) {
        Image(systemName: "exclamationmark.triangle.fill")
        VStack(alignment: .leading, spacing: 4) {
          RText("\(L.t("exchange.price_impact.you_are_losing_prefix")) \(AmountFormatting.nativeDisplay(loss))", .sub15, weight: .bold,
                token: impact >= Decimal(string: "0.1")! ? .red : .orange)
          RText(L.t("exchange.price_impact.small_market_try_smaller_amount"), .caption13, weight: .medium, token: .labelTertiary)
        }
      }
      .rainbowForeground(impact >= Decimal(string: "0.1")! ? .red : .orange)
    }
  }
}

// Port of src/__swaps__/screens/Swap/components/GasPanel.tsx
// Title 20pt heavy, gap 28; fee rows gap 24; bottom inset 30.
// EIP-1559: current base fee, max base fee and optional miner tip; legacy: gas price.
struct SwapGasPanel: View {
  let suggestions: SendGasSuggestions
  @Binding var speed: SendGasSpeed
  @Binding var customFee: (base: Decimal, priority: Decimal)?
  @Binding var legacyGasPrice: Decimal?
  let gasLimit: Int?
  let ethPrice: Double?
  var isEIP1559 = true
  var supportsPriorityFee = true
  @State private var explanation: ExplainType?

  private var current: Decimal { Decimal(string: suggestions.data.currentBaseFee) ?? 0 }
  private var base: Decimal { speed == .custom ? (customFee?.base ?? suggestions.maxBaseFee(for: .normal)) : suggestions.maxBaseFee(for: speed) }
  private var priority: Decimal { speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed) }
  private var step: Decimal {
    let count = AmountFormatting.plainString(current).count
    return max(100_000, pow(10, max(0, count - 2)))
  }
  private var warning: String? {
    if base < current * Decimal(string: "0.2")! { return L.t("gas.likely_to_fail") }
    if base > suggestions.maxBaseFee(for: .urgent) * Decimal(string: "1.1")! { return L.t("gas.higher_than_suggested") }
    if base < suggestions.maxBaseFee(for: .normal) * Decimal(string: "0.9")! { return L.t("gas.lower_than_suggested") }
    return nil
  }
  private var maxFee: Decimal { isEIP1559 ? base + priority : (legacyGasPrice ?? 0) }

  var body: some View {
    VStack(spacing: 28) {
      RText(L.t("gas.gas_settings"), .title20, weight: .heavy)
      VStack(spacing: 24) {
        if isEIP1559 {
          HStack {
            explainLabel(L.t("gas.current_base_fee"), type: .currentBaseFee(trend: .none, value: AmountFormatting.plainString(current / pow(10, 9))))
            Spacer()
            value("\(AmountFormatting.plainString(current / pow(10, 9))) Gwei")
          }
          HStack {
            VStack(alignment: .leading, spacing: 8) {
              explainLabel(L.t("gas.max_base_fee"), type: .maxBaseFee)
              if let warning { RText(warning, .caption13, weight: .medium, token: .orange) }
            }
            Spacer()
            input(base) { updated in customFee = (updated, priority); speed = .custom }
          }
          if supportsPriorityFee {
            HStack {
              explainLabel(L.t("gas.miner_tip"), type: .minerTip)
              Spacer()
              input(priority) { updated in customFee = (base, updated); speed = .custom }
            }
          }
        } else {
          HStack {
            explainLabel(L.t("gas.gas_price"), type: .maxBaseFee)
            Spacer()
            input(legacyGasPrice ?? 0) { legacyGasPrice = $0; speed = .custom }
          }
        }
        Rectangle().fill(RColor.separator.opacity(0.03)).frame(height: 1)
        HStack {
          RText(L.t("gas.max_transaction_fee"), .sub15, weight: .semibold, token: .labelTertiary)
          Spacer()
          if let gasLimit, let ethPrice {
            value(AmountFormatting.nativeDisplay(maxFee * Decimal(gasLimit) / pow(10, 18) * Decimal(ethPrice)))
          } else {
            value("--")
          }
        }
      }.padding(.bottom, 30)
    }
    .padding(.horizontal, 12)
    .explainSheet(item: $explanation)
  }

  private func value(_ text: String) -> some View {
    RText(text, .sub15, weight: .heavy, token: .labelSecondary)
  }

  private func explainLabel(_ title: String, type: ExplainType) -> some View {
    Button { explanation = type } label: {
      HStack(spacing: 4) {
        RText(title, .sub15, weight: .semibold, token: .labelTertiary)
        Image(systemName: "questionmark.circle.fill").font(.system(size: 13, weight: .bold))
          .foregroundStyle(RColor.labelTertiary)
      }
    }.buttonStyle(.pressAnimation())
  }

  private func input(_ amount: Decimal, set: @escaping (Decimal) -> Void) -> some View {
    HStack(spacing: 6) {
      stepButton("minus") { set(max(0, amount - step)) }
      RText(AmountFormatting.plainString(amount / pow(10, 9)), .sub15, weight: .bold, token: .labelSecondary)
        .monospacedDigit()
      stepButton("plus") { set(amount + step) }
      value("Gwei")
    }
  }

  private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 10, weight: .black))
        .foregroundStyle(RColor.labelTertiary.opacity(0.56))
        .frame(width: 20, height: 16)
        .background(RColor.fillSecondary.opacity(0.12), in: Capsule())
        .frame(width: 36, height: 44).contentShape(Rectangle())
    }.buttonStyle(.pressAnimation())
      .accessibilityLabel(icon == "plus" ? "Increase gas" : "Decrease gas")
  }
}

// Port of src/__swaps__/screens/Swap/components/SwapBottomPanel.tsx
// Hold action: 48 high, radius 24, heavy 20pt, scale 0.9; progress 400ms
// sine-in-out; release early springs to zero; successful hold emits success haptic.
struct SwapHoldButton: View {
  var isBridge = false
  var disabled = false
  var color: Color
  var textColor: Color
  var onPressingChanged: (Bool) -> Void = { _ in }
  let action: () -> Void
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(color)
        Capsule().fill(textColor.opacity(0.22))
          .frame(width: geometry.size.width * progress)
          .opacity(progress > 0.04 && progress < 1 ? 1 : 0)
        HStack {
          Spacer()
          RText(isBridge ? L.t("swap.actions.hold_to_bridge") : L.t("swap.actions.hold_to_swap"), .title20, weight: .heavy, color: textColor)
          Spacer()
        }
        Image(systemName: "faceid").font(.system(size: 20, weight: .heavy))
          .foregroundStyle(textColor).padding(.leading, 20).accessibilityHidden(true)
      }
      .clipShape(Capsule())
      .opacity(disabled ? 0.6 : 1)
      .scaleEffect(pressing ? 0.9 : 1)
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 30, pressing: { down in
        guard !disabled else { return }
        pressing = down
        onPressingChanged(down)
        if down {
          withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { progress = 1 }
        } else {
          withAnimation(reduceMotion ? nil : .spring()) { progress = 0 }
        }
      }, perform: {
        guard !disabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        action()
      })
      .accessibilityElement()
      .accessibilityLabel(isBridge ? L.t("swap.actions.hold_to_bridge") : L.t("swap.actions.hold_to_swap"))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { if !disabled { action() } }
      .accessibilityIdentifier("swap-bottom-action-button")
    }
    .frame(height: 48)
  }
}
