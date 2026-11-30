// Port of src/systems/funding/components/DepositScreen.tsx
// Components of the funding deposit screen (src/systems/funding/components): DepositFooter.tsx (hold button via
// features/perps/components/PerpsSwapButton.tsx), deposit/gas/* (GasMenu, SelectedGasSpeed, EstimatedGasFee, GasFeeText),
// DepositScreen.tsx DepositSlider (perps SliderWithLabels), the number pad, and the InputValueCaret.
import SwiftUI
import UIKit

// MARK: - Asset color

enum FundingAssetColor {
  /// `minifiedAsset.highContrastColor` resolved for the mode; '#999999' when no asset (DepositAmountInput.tsx:53-55).
  static func assetColor(hex: String?, dark: Bool, isNativeETH: Bool = false, fallback: Color? = nil) -> Color {
    if isNativeETH { return (dark ? RColor.Perps.neutral : RColor.Perps.fundingNativeLight) }
    guard let value = hex?.trimmingCharacters(in: CharacterSet(charactersIn: "#")), value.count == 6, let rgb = UInt32(value, radix: 16) else {
      return fallback ?? RColor.Perps.fundingFallback
    }
    if rgb == 0x25292E { return (dark ? RColor.Perps.neutral : RColor.Perps.fundingNativeLight) }
    let color = Color(hex: rgb)
    guard dark else { return color }
    let components = [Double((rgb >> 16) & 255), Double((rgb >> 8) & 255), Double(rgb & 255)].map { component -> Double in
      let value = component / 255
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    let contrast = (0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2] + 0.05) / 0.05
    guard contrast < 3 else { return color }
    // Same HSL lift as the swap input (getHighContrastColor): raise lightness for low-contrast colors on dark surfaces.
    var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
    UIColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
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
}

// MARK: - Hold to deposit

/// PerpsSwapButton: 48pt capsule, 400ms hold (sine in-out) with a brightened progress fill, scale 0.9 while pressed,
/// success haptic on completion, 0.4 opacity while disabled. Dark: accent fill under a 12% black wash with a 2pt label@0.16
/// stroke and black label; light: accent fill with white label.
struct FundingHoldButton: View {
  let label: String
  let accent: Color
  let disabled: Bool
  let onHold: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @State private var pressing = false
  @State private var progress: CGFloat = 0

  var body: some View {
    let dark = colorScheme == .dark
    GeometryReader { geometry in
      ZStack(alignment: .leading) {
        Capsule().fill(accent)
        if dark { Capsule().fill(RColor.Perps.fundingWash) }
        Capsule().fill((dark ? RColor.Perps.fundingProgressDark : RColor.Perps.fundingProgressLight))
          .frame(width: geometry.size.width * progress)
          .opacity(progress > 0.04 && progress < 0.96 ? 1 : 0)
        HStack {
          Spacer(minLength: 0)
          RText(label, .title20, weight: .black, color: dark ? .black : .white, numberOfLines: 1)
          Spacer(minLength: 0)
        }.padding(.horizontal, 12)
      }
      .clipShape(Capsule())
      .overlay(Capsule().strokeBorder(RColor.label.opacity(dark ? 0.16 : 0), lineWidth: 2))
      .opacity(disabled ? 0.4 : 1)
      .scaleEffect(pressing ? 0.9 : 1)
      .contentShape(Capsule())
      .onLongPressGesture(minimumDuration: 0.4, maximumDistance: 30, pressing: { down in
        guard !disabled else { return }
        pressing = down
        if down {
          progress = 0
          withAnimation(.easeInOut(duration: 0.4)) { progress = 1 }
        } else {
          withAnimation(.spring()) { progress = 0 }
        }
      }, perform: {
        guard !disabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        progress = 0
        onHold()
      })
      .allowsHitTesting(!disabled)
      .accessibilityElement()
      .accessibilityLabel(label)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { if !disabled { onHold() } }
    }
    .frame(height: 48)
  }
}

// MARK: - Gas menu

/// GasButton: speed + estimated fee, opening GasMenu; the menu is disabled while sponsored.
struct FundingGasButton: View {
  let suggestions: GasSuggestions?
  @Binding var speed: GasSpeed
  let feeText: String?
  let isLoading: Bool
  let isSponsored: Bool
  @State private var pulse = false

  var body: some View {
    Menu {
      // systems/funding/components/deposit/gas/GasMenu.tsx:30-43 uses a subtitle, not part of the title.
      if let suggestions {
        ForEach([GasSpeed.normal, .fast, .urgent], id: \.self) { option in
          Button {
            speed = option
          } label: {
            Label {
              Text(L.t("gas.speeds.\(option.rawValue)"))
              Text(suggestions.rangeDescription(option))
            } icon: {
              Image(systemName: option.symbol)
            }
          }
        }
      }
    } label: {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 5) {
          RText(speed == .normal ? "\u{10042B}" : speed == .fast ? "\u{10066D}" : "\u{1002E6}", .caption13, weight: .bold, token: speed == .normal ? .blue : speed == .fast ? .red : .yellow).frame(width: 18, height: 10)
          RText(L.t("gas.speeds.\(speed.rawValue)"), .sub15, weight: .heavy)
          RText("\u{10018F}", .caption13, weight: .bold, token: .labelSecondary).frame(width: 12, height: 10)
        }
        .opacity(isSponsored ? 0 : 1)
        HStack(spacing: 4) {
          RText("\u{100D5F}", .mini11, weight: .heavy, token: .labelQuaternary).frame(width: 18, height: 10)
          RText(feeText ?? "--", .sub15, weight: .bold, token: feeText == nil || isLoading ? .labelQuaternary : .labelTertiary)
            .monospacedDigit()
            .opacity(isLoading ? (pulse ? 1 : 0.5) : 1)
            .strikethrough(isSponsored && feeText != nil)
          if isSponsored && feeText != nil {
            RText(L.t("perps.deposit.gas_sponsored"), .sub15, weight: .bold, token: .green)
          }
        }
      }
    }
    .disabled(suggestions == nil || isSponsored)
    .onChange(of: isLoading) { _, loading in
      if loading { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true } } else { pulse = false }
    }
    .accessibilityIdentifier("gas-speed-pager")
  }
}

// MARK: - Slider

/// DepositSlider (SliderWithLabels): `[icon] Depositing 25%` + Max, 10pt bar (16 while dragging) with a 16pt scrubber.
struct FundingDepositSlider: View {
  /// 0...100
  let progress: Double
  let hasBalance: Bool
  let icon: URL?
  let symbol: String
  let color: Color
  let onChange: (Double) -> Void
  let onMax: () -> Void
  @State private var dragging = false
  @State private var position = 0.0
  @State private var dragStart = 0.0

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 6) {
        if !symbol.isEmpty { RainbowCoinIcon(icon: icon, symbol: symbol, size: 16) }
        if hasBalance { RText(L.t("perps.deposit.slider_label"), .sub15, weight: .bold, token: .labelQuaternary) }
        RText(hasBalance ? "\(Int((position * 100).rounded()))%" : L.t("perps.deposit.no_balance"), .sub15, weight: .heavy, token: .labelSecondary)
          .opacity(hasBalance && position > 0 ? 1 : 0.2)
        Spacer()
        Button(L.t("swap.max")) {
          guard hasBalance else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
          }
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
          onMax()
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 15))
        .foregroundStyle(hasBalance ? color : RColor.labelSecondary.opacity(0.2))
      }
      GeometryReader { geometry in
        let width = max(geometry.size.width, 1)
        FundingSliderTrack(width: width, position: position, color: color, dragging: dragging)
        .contentShape(Rectangle().inset(by: -10))
        .gesture(DragGesture(minimumDistance: 0)
          .onChanged { gesture in
            if !dragging {
              dragging = true
              dragStart = position
              UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
            guard hasBalance else { return }
            let raw = dragStart + Double(gesture.translation.width / width)
            position = min(1, max(0, raw))
            onChange(position * 100)
          }
          .onEnded { _ in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragging = false }
            if !hasBalance {
              if position > 0 { UINotificationFeedbackGenerator().notificationOccurred(.error) }
              position = 0
            }
          })
        .accessibilityElement()
        .accessibilityLabel(L.t("perps.deposit.slider_label"))
        .accessibilityValue("\(Int((position * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
          guard hasBalance else { return }
          let next = min(1, max(0, position + (direction == .increment ? 0.25 : -0.25)))
          position = next
          onChange(next * 100)
        }
      }.frame(height: 16)
    }
    .padding(.horizontal, 20)
    .frame(height: 78)
    .onAppear { position = progress / 100 }
    .onChange(of: progress) { _, value in if !dragging { position = value / 100 } }
  }
}

// MARK: - Number pad

/// Shared swap keypad with its source-specific repeat timing.
struct FundingNumberPad: View {
  let onKey: (String) -> Void
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    VStack(spacing: 6) {
      ((colorMode?.isDark ?? (scheme == .dark)) ? RColor.Perps.fundingDividerDark : RColor.Perps.fundingDividerLight)
        .frame(height: 1)
      NumberPad(style: NumberPadStyle(height: 202, repeatDelay: 200_000_000, repeatInterval: 69_000_000)) { key in
        switch key {
        case .digit(let digit): onKey(String(digit))
        case .decimal: onKey(".")
        case .backspace: onKey("delete")
        }
      }
    }
    .frame(height: 209, alignment: .top)
  }
}

// MARK: - Caret

/// InputValueCaret: 400ms hold then blink.
struct FundingCaret: View {
  let color: Color
  let value: String
  @Environment(\.scenePhase) private var scenePhase
  @State private var visible = true

  var body: some View {
    RoundedRectangle(cornerRadius: 1).fill(color)
      .frame(width: 3, height: 41)
      .opacity(visible ? 1 : 0)
      .task(id: "\(value)|\(scenePhase)") {
        visible = true
        guard scenePhase == .active else { return }
        // RN InputValueCaret.tsx:32-42 animates the caret on a 400 ms interval.
        while !Task.isCancelled {
          try? await Task.sleep(for: .milliseconds(400))
          guard !Task.isCancelled else { return }
          visible.toggle()
        }
      }
      .accessibilityHidden(true)
  }
}

enum FundingAssets {
  static let usdcIconURL = URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668633498/assets/ethereum/0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48.png")
}
// MARK: - Slider

/// SliderWithLabels as WithdrawalScreen configures it: icon, title, percentage, Max (always enabled), 10pt bar (16 while
/// dragging) with a 16pt scrubber. `progress` (0...100) is driven by the flow, so a number pad entry moves the thumb.
struct FundingWithdrawalSlider: View {
  let progress: Double
  let accent: Color
  let iconURL: URL?
  let onChange: (Double) -> Void
  let onMax: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @State private var dragging = false
  @State private var dragStart = 0.0

  private var position: Double { min(1, max(0, progress / 100)) }

  var body: some View {
    VStack(spacing: 14) {
      HStack(spacing: 6) {
        RainbowCoinIcon(icon: iconURL, symbol: "USDC", size: 16)
        HStack(spacing: 3) {
          RText(L.t("perps.withdraw.slider_label"), .sub15, weight: .bold, token: colorScheme == .dark ? .labelQuaternary : .labelTertiary)
          RText("\(Int(progress.rounded()))%", .sub15, weight: .heavy, token: .labelSecondary)
            .opacity(progress.rounded() == 0 ? 0.2 : 1)
        }
        Spacer()
        Button(L.t("swap.max")) {
          UIImpactFeedbackGenerator(style: .medium).impactOccurred()
          onMax()
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 15))
        .foregroundStyle(RColor.labelSecondary)
      }
      GeometryReader { geometry in
        let width = max(geometry.size.width, 1)
        FundingSliderTrack(width: width, position: position, color: accent, dragging: dragging)
        .contentShape(Rectangle().inset(by: -10))
        .gesture(DragGesture(minimumDistance: 0)
          .onChanged { gesture in
            if !dragging {
              dragging = true
              dragStart = position
              UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
            let next = min(1, max(0, dragStart + Double(gesture.translation.width / width)))
            onChange(next * 100)
          }
          .onEnded { _ in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragging = false }
          })
        .accessibilityElement()
        .accessibilityLabel(L.t("perps.withdraw.slider_label"))
        .accessibilityValue("\(Int(progress.rounded())) percent")
        .accessibilityAdjustableAction { direction in
          onChange(min(100, max(0, progress + (direction == .increment ? 25 : -25))))
        }
      }.frame(height: 16)
    }
    .padding(.horizontal, 20)
    .frame(height: 78)
    .animation(dragging ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: progress)
  }
}

private struct FundingSliderTrack: View {
  let width: CGFloat
  let position: Double
  let color: Color
  let dragging: Bool

  var body: some View {
    HStack(spacing: 0) {
      RoundedRectangle(cornerRadius: 8).fill(color.opacity(dragging ? 1 : 0.9))
        .frame(width: max(0, width - 16) * CGFloat(position))
      RoundedRectangle(cornerRadius: 4).fill(RColor.label)
        .frame(width: 4, height: (dragging ? 16 : 10) * 5 / 6).frame(width: 16)
      RoundedRectangle(cornerRadius: 8).fill(RColor.separatorSecondary)
    }
    .frame(height: dragging ? 16 : 10)
    .frame(height: 16)
  }
}
