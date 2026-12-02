// Port of src/__swaps__/screens/Swap/components/ReviewPanel.tsx
import SwiftUI
import UIKit

enum SwapLabColor {
  static func adjust(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, lightness: CGFloat, saturation: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
    func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    let red = linear(r), green = linear(g), blue = linear(b)
    func lab(_ c: CGFloat) -> CGFloat { c > 0.008856452 ? pow(c, 1 / 3) : c / 0.12841855 + 16 / 116 }
    let x = lab((red * 0.4124564 + green * 0.3575761 + blue * 0.1804375) / 0.95047)
    let y = lab(red * 0.2126729 + green * 0.7151522 + blue * 0.0721750)
    let z = lab((red * 0.0193339 + green * 0.1191920 + blue * 0.9503041) / 1.08883)
    let a = 500 * (x - y), b = 200 * (y - z)
    let chroma = hypot(a, b)
    let factor = chroma > 0 ? (chroma + saturation * 18) / chroma : 1
    let fy = (116 * y - 16 + lightness * 18 + 16) / 116
    func xyz(_ c: CGFloat) -> CGFloat { c * c * c > 0.008856452 ? c * c * c : 0.12841855 * (c - 16 / 116) }
    let nx = 0.95047 * xyz(fy + a * factor / 500), ny = xyz(fy), nz = 1.08883 * xyz(fy - b * factor / 200)
    func srgb(_ c: CGFloat) -> CGFloat {
      let value = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
      return min(max(value, 0), 1)
    }
    return (srgb(3.2404542 * nx - 1.5371385 * ny - 0.4985314 * nz),
            srgb(-0.9692660 * nx + 1.8760108 * ny + 0.0415560 * nz),
            srgb(0.0556434 * nx - 0.2040259 * ny + 1.0572252 * nz))
  }
}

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
        row(L.t("settings.network"), icon: "􀤆") {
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
        row(isInputBased ? L.t("expanded_state.swap_details_v2.minimum_received") : L.t("expanded_state.swap_details_v2.maximum_sold"), icon: "􀄩") {
          value(minimumOrMaximum)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review-panel-min-received-or-max-sold-label")
        row(L.t("expanded_state.swap_details_v2.rainbow_fee"), icon: "􀘾") {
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

  private var separator: some View { Rectangle().fill(RColor.separator.opacity(0.03)).frame(height: 4.0 / 3.0) }

  private func label(_ title: String, icon: String) -> some View {
    HStack(spacing: 12) {
      RText(icon, RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .bold), token: .labelTertiary)
        .frame(width: 16, height: 9)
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
  @State private var explanation: ExplainContent?
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(spacing: 6) {
      HStack(spacing: 12) {
        RText("􀘩", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .bold), token: .labelTertiary).frame(width: 16, height: 9)
        RText(L.t("exchange.slippage_tolerance"), .sub15, weight: .semibold, token: .labelTertiary)
          .fixedSize(horizontal: true, vertical: false)
      }
      Button { explanation = .slippage } label: {
        RText("􀅴", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .semibold), token: .labelTertiary)
          .opacity(0.24).frame(width: 20, height: 32)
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
      RText(icon == "plus" ? "􀅼" : "􀅽", RainbowType(size: 10, lineHeight: 10, tracking: 0, weight: .black), token: .labelTertiary)
        .frame(width: 20, height: 16)
        .rainbowBackground(.fillSecondary, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(RColor.separator.opacity(0.06), lineWidth: 1))
        .frame(width: 32, height: 44).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(icon == "plus" ? "Increase slippage" : "Decrease slippage")
      .accessibilityIdentifier(icon == "plus" ? "slippage-increment-button" : "slippage-decrement-button")
  }
}


// Port of src/__swaps__/screens/Swap/components/GasPanel.tsx
// EIP-1559: current base fee, max base fee and optional miner tip; legacy: gas price.
struct SwapGasPanel: View {
  let suggestions: GasSuggestions
  @Binding var speed: GasSpeed
  @Binding var customFee: (base: Decimal, priority: Decimal)?
  @Binding var legacyGasPrice: Decimal?
  let gasLimit: Int?
  let ethPrice: Double?
  var isEIP1559 = true
  var supportsPriorityFee = true
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var explanation: ExplainContent?

  private var current: Decimal { Decimal(string: suggestions.data.currentBaseFee) ?? 0 }
  private var trend: (type: ExplainContent.BaseFeeTrend, text: String, color: Color)? {
    switch suggestions.data.baseFeeTrend {
    case -1: return (.falling, "􀄱 \(L.t("gas.card.falling"))", .green60)
    case 0: return (.stable, "􀆮  \(L.t("gas.card.stable"))", RColor.Legacy.yellowFavorite)
    case 1: return (.rising, "􀰾  \(L.t("gas.card.rising"))", .orange60)
    case 2: return (.surging, "􀇿  \(L.t("gas.card.surging"))", .red60)
    default: return nil
    }
  }
  private var base: Decimal { speed == .custom ? (customFee?.base ?? suggestions.maxBaseFee(for: .normal)) : suggestions.maxBaseFee(for: speed) }
  private var priority: Decimal { speed == .custom ? (customFee?.priority ?? suggestions.priority(for: .normal)) : suggestions.priority(for: speed) }
  private var step: Decimal {
    guard suggestions.isEIP1559 else { return 100_000 }
    let baseFee = suggestions.data.currentBaseFee
    guard !baseFee.isEmpty, Decimal(string: baseFee) != nil else { return 100_000 }
    return baseFee.count == 1 ? Decimal(string: "0.1")! : pow(10, baseFee.count - 2)
  }
  private var warning: String? {
    if base < current * Decimal(string: "0.2")! { return L.t("gas.likely_to_fail") }
    if base > suggestions.maxBaseFee(for: .urgent) * Decimal(string: "1.1")! { return L.t("gas.higher_than_suggested") }
    if base < suggestions.maxBaseFee(for: .normal) * Decimal(string: "0.9")! { return L.t("gas.lower_than_suggested") }
    return nil
  }
  private var maxFee: Decimal {
    isEIP1559
      ? min(Decimal(string: suggestions.data.currentBaseFee) ?? base, base) + priority
      : (speed == .custom ? legacyGasPrice ?? suggestions.maxFee(for: .normal) : suggestions.maxFee(for: speed))
  }

  var body: some View {
    VStack(spacing: 28) {
      RText(L.t("gas.gas_settings"), .title20, weight: .heavy)
      VStack(spacing: 24) {
        if isEIP1559 {
          HStack {
            explainLabel(L.t("gas.current_base_fee"), type: .currentBaseFee(trend: trend?.type ?? .none, value: gasDisplay(current)))
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
              if let trend {
                RText(trend.text, .caption13, weight: .bold, color: trend.color)
              }
              value(gasDisplay(current))
            }
            .padding(.top, trend == nil ? 0 : -16)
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
            input(speed == .custom ? legacyGasPrice ?? suggestions.maxFee(for: .normal) : suggestions.maxFee(for: speed)) { legacyGasPrice = $0; speed = .custom }
          }
        }
        Rectangle().fill(RColor.separator.opacity(0.03)).frame(height: 1)
        HStack {
          RText(L.t("gas.max_transaction_fee"), .sub15, weight: .semibold, token: .labelTertiary)
          Spacer()
          if let gasLimit, let ethPrice {
            value(AmountFormatting.nativeDisplay(maxFee * Decimal(gasLimit) / pow(10, 18) * Decimal(ethPrice), currency: currency))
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

  private func explainLabel(_ title: String, type: ExplainContent) -> some View {
    Button { explanation = type } label: {
      HStack(spacing: 4) {
        RText(title, .sub15, weight: .semibold, token: .labelTertiary)
        RText("􀅴", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .bold), token: .labelTertiary)
      }
    }.buttonStyle(.pressAnimation())
  }

  // GasPanel.tsx:143-144,164 and helpers/utilities.ts:536-550 truncate for display.
  private func gasDisplay(_ wei: Decimal) -> String {
    let gwei = wei / pow(10, 9)
    if gwei == 0 { return "0.0" }
    if gwei < Decimal(string: "0.0001")! { return "<0.0001" }
    let parts = AmountFormatting.plainString(gwei).split(separator: ".", omittingEmptySubsequences: false)
    let digits = gwei >= 1 ? 2 : 4
    let fraction = parts.count > 1 ? String(parts[1]) : ""
    return String(parts[0]) + "." + String((fraction + String(repeating: "0", count: digits)).prefix(digits))
  }

  private func input(_ amount: Decimal, set: @escaping (Decimal) -> Void) -> some View {
    HStack(spacing: 6) {
      stepButton("minus") {
        let updated = amount - step
        set(updated < 100_000 ? 0 : updated)
      }
      RText(gasDisplay(amount), .sub15, weight: .bold, token: .labelSecondary)
        .monospacedDigit()
      stepButton("plus") { set(amount + step) }
      value("Gwei")
    }
  }

  private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      RText(icon == "plus" ? "􀅼" : "􀅽", RainbowType(size: 10, lineHeight: 10, tracking: 0, weight: .black),
            color: RColor.labelTertiary.opacity(0.56))
        .frame(width: 20, height: 16)
        .background(RColor.fillSecondary.opacity(0.12), in: Capsule())
        .contentShape(Rectangle())
    }.buttonStyle(.pressAnimation())
      .accessibilityLabel(icon == "plus" ? "Increase gas" : "Decrease gas")
  }
}

// Port of src/__swaps__/screens/Swap/components/SwapBottomPanel.tsx
struct SwapHoldButton: View {
  var isBridge = false
  var disabled = false
  var color: Color
  var textColor: Color
  var showsRewards = false
  var onRewardsInfo: () -> Void = {}
  var onPressingChanged: (Bool) -> Void = { _ in }
  let action: () -> Void
  @State private var pressing = false
  @State private var progress: CGFloat = 0
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(color)
        SwapHoldProgress(progress: progress, color: SwapHoldProgress.brightened(color, isDark: colorScheme == .dark))
          .frame(width: geometry.size.width, height: geometry.size.height)
        HStack(spacing: 6) {
          RText("􀎽", RainbowType(size: 20, lineHeight: 20, tracking: 0, weight: .heavy), color: textColor)
            .accessibilityHidden(true)
          VStack(spacing: 3) {
            RText(isBridge ? L.t("swap.actions.hold_to_bridge") : L.t("swap.actions.hold_to_swap"), .title20, weight: .heavy, color: textColor)
            if showsRewards {
              RText(L.t("swap.actions.earning_rewards"), .caption13, weight: .bold, color: textColor)
            }
          }
          .frame(maxWidth: .infinity)
          if showsRewards {
            Button(action: onRewardsInfo) {
              RText("􀅴", RainbowType(size: 13, lineHeight: 16, tracking: 0, weight: .heavy), color: textColor)
                .frame(width: 32, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L.t("swap.actions.earning_rewards"))
          }
        }
        .padding(.horizontal, 20)
      }
      .clipShape(Capsule())
      .opacity(disabled ? 0.6 : 1)
      // SwapActionButton.tsx:104; animationConfigs.ts:14,66.
      .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.4), value: disabled)
      .scaleEffect(pressing ? 0.9 : 1)
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 30, pressing: { down in
        guard !disabled else { return }
        pressing = down
        onPressingChanged(down)
        if down {
          // SwapBottomPanel.tsx:185-195; animationConfigs.ts:26,46.
          withAnimation(.timingCurve(0.37, 0, 0.63, 1, duration: 0.4)) { progress = 1 }
        } else {
          withAnimation(.interpolatingSpring(mass: 3, stiffness: 800, damping: 500)) { progress = 0 }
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

// SwapActionButton.tsx:227-278: chroma.js LCH saturation and Lab brightening.
private struct SwapHoldProgress: View, Animatable {
  var progress: CGFloat
  let color: Color


  var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  private var opacity: Double {
    let p = min(max(progress, 0), 1)
    return Double(min(max((p - 0.04) / 0.16, 0), max((1 - p) / 0.04, 0), 1))
  }

  static func brightened(_ color: Color, isDark: Bool) -> Color {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
    UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: isDark ? .dark : .light))
      .getRed(&r, green: &g, blue: &b, alpha: &alpha)
    let adjusted = SwapLabColor.adjust(r, g, b, lightness: isDark ? 0.5 : 0.3, saturation: isDark ? 0.15 : 0.1)
    return Color(red: Double(adjusted.0), green: Double(adjusted.1), blue: Double(adjusted.2))
  }

  var body: some View {
    GeometryReader { geometry in
      Rectangle()
        .fill(color)
        .shadow(color: color, radius: 6, x: 12)
        .frame(width: geometry.size.width * min(max(progress, 0), 1))
        .opacity(opacity)
    }
    .allowsHitTesting(false)
  }
}
}
