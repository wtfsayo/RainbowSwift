import CoreText
import SwiftUI
import UIKit

// Port of src/components/animated-number/AnimatedNumber.tsx.
struct AnimatedNumber: View {
  let value: String
  let type: RainbowType
  var weight: RainbowWeight = .heavy
  var color: Color?
  var disabled = false
  var tabularNumbers = false
  var easingMaskColor: Color = .white
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.rainbowAccentColor) private var accent

  var body: some View {
    let color = color ?? RForeground.label.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light), accent: accent)
    // RN AnimatedNumber.tsx:59-62 and animationConfigs.ts:78-80 disable transitions in tests.
    if disabled || AppEnvironment.isTest {
      Text(value)
        .font(tabularNumbers ? .custom(weight.rawValue, size: type.size).monospacedDigit() : .custom(weight.rawValue, size: type.size))
        .tracking(type.tracking)
        .foregroundStyle(color)
        .lineLimit(1)
        .truncationMode(.tail)
        .modifier(CapsizeTrim(size: type.size, lineHeight: type.lineHeight))
    } else {
      let characters = Array(value)
      HStack(spacing: 0) {
        ForEach(Array(characters.indices.reversed()), id: \.self) { index in
          let character = characters[characters.count - index - 1]
          Group {
            if let digit = character.asciiValue, digit >= 48, digit <= 57 {
              RollingNumberDigit(digit: Int(digit - 48), type: type, weight: weight, color: color, tabularNumbers: tabularNumbers)
            } else {
              Text(String(character))
                .font(.custom(weight.rawValue, size: type.size))
                .tracking(type.tracking)
                .foregroundStyle(color)
                .frame(height: type.lineHeight)
            }
          }
          // AnimatedNumber.tsx:37-61,229-245,486-499: custom easing and 80% entrance duration.
          .transition(.asymmetric(
            insertion: .modifier(
              active: NumberCharacterTransition(progress: 0, isInsertion: true, digitHeight: type.lineHeight),
              identity: NumberCharacterTransition(progress: 1, isInsertion: true, digitHeight: type.lineHeight)
            ).animation(.linear(duration: 0.44)),
            removal: .modifier(
              active: NumberCharacterTransition(progress: 1, isInsertion: false, digitHeight: type.lineHeight),
              identity: NumberCharacterTransition(progress: 0, isInsertion: false, digitHeight: type.lineHeight)
            ).animation(.linear(duration: 0.55))
          ))
        }
      }
      .animation(.linear(duration: 0.55), value: characters.count)
      .overlay(alignment: .top) {
        edgeGradient(startPoint: .top, endPoint: .bottom)
      }
      .overlay(alignment: .bottom) {
        edgeGradient(startPoint: .bottom, endPoint: .top)
      }
      .modifier(CapsizeTrim(size: type.size, lineHeight: type.lineHeight))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(value)
    }
  }

  private func edgeGradient(startPoint: UnitPoint, endPoint: UnitPoint) -> some View {
    LinearGradient(stops: (0...16).map { step in
      let position = Double(step) / 16
      let opacity = (1 + cos(.pi * position)) / 2
      return .init(color: easingMaskColor.opacity(opacity), location: position)
    }, startPoint: startPoint, endPoint: endPoint)
    .frame(height: type.lineHeight * 0.1)
    .allowsHitTesting(false)
  }
}

private struct NumberCharacterTransition: AnimatableModifier {
  var progress: Double
  let isInsertion: Bool
  let digitHeight: CGFloat

  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    let eased = DigitReel.eased(progress)
    content
      .opacity(isInsertion ? eased : 1 - eased)
      .offset(y: isInsertion ? 0 : -9 * digitHeight * CGFloat(eased))
  }
}

private struct RollingNumberDigit: View {
  let digit: Int
  let type: RainbowType
  let weight: RainbowWeight
  let color: Color
  let tabularNumbers: Bool
  @State private var from: Double
  @State private var target: Double
  @State private var progress: Double = 1

  init(digit: Int, type: RainbowType, weight: RainbowWeight, color: Color, tabularNumbers: Bool) {
    self.digit = digit
    self.type = type
    self.weight = weight
    self.color = color
    self.tabularNumbers = tabularNumbers
    _from = State(initialValue: Double(digit))
    _target = State(initialValue: Double(digit))
  }

  var body: some View {
    DigitReel(from: from, target: target, progress: progress, type: type, weight: weight, color: color, tabularNumbers: tabularNumbers)
      .onChange(of: digit) { _, newValue in
        from = target
        target = Double(newValue)
        progress = 0
        DispatchQueue.main.async {
          withAnimation(.linear(duration: 0.55)) { progress = 1 }
        }
      }
  }
}

private struct DigitReel: View, Animatable {
  let from: Double
  let target: Double
  var progress: Double
  let type: RainbowType
  let weight: RainbowWeight
  let color: Color
  let tabularNumbers: Bool
  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }

  private static let easing: [Double] = [
    0, 0.005, 0.019, 0.039, 0.066, 0.096, 0.129, 0.165, 0.202, 0.24, 0.278, 0.316, 0.354, 0.39, 0.426, 0.461, 0.494, 0.526, 0.557, 0.586,
    0.614, 0.64, 0.665, 0.689, 0.711, 0.731, 0.751, 0.769, 0.786, 0.802, 0.817, 0.831, 0.844, 0.856, 0.867, 0.877, 0.887, 0.896, 0.904, 0.912,
    0.919, 0.925, 0.931, 0.937, 0.942, 0.947, 0.951, 0.955, 0.959, 0.962, 0.965, 0.968, 0.971, 0.973, 0.976, 0.978, 0.98, 0.981, 0.983, 0.984,
    0.986, 0.987, 0.988, 0.989, 0.99, 0.991, 0.992, 0.992, 0.993, 0.994, 0.994, 0.995, 0.995, 0.996, 0.996, 0.9963, 0.9967, 0.9969, 0.9972,
    0.9975, 0.9977, 0.9979, 0.9981, 0.9982, 0.9984, 0.9985, 0.9987, 0.9988, 0.9989, 1
  ]

  static func eased(_ progress: Double) -> Double {
    let position = min(max(progress, 0), 1) * Double(easing.count - 1)
    let index = Int(position)
    let next = min(index + 1, easing.count - 1)
    return easing[index] + (easing[next] - easing[index]) * (position - Double(index))
  }

  var body: some View {
    let current = from + (target - from) * Self.eased(progress)
    let baseFont = UIFont(name: weight.rawValue, size: type.size) ?? .systemFont(ofSize: type.size)
    let descriptor = baseFont.fontDescriptor.addingAttributes([
      .featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType, UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]
    ])
    let font = tabularNumbers ? UIFont(descriptor: descriptor, size: type.size) : baseFont
    let width = (String(Int(target)) as NSString).size(withAttributes: [.font: font]).width + type.tracking
    VStack(spacing: 0) {
      ForEach(0..<10) { value in
        Text(String(value))
          .font(tabularNumbers ? .custom(weight.rawValue, size: type.size).monospacedDigit() : .custom(weight.rawValue, size: type.size))
          .tracking(type.tracking)
          .foregroundStyle(color)
          .frame(width: width, height: type.lineHeight)
      }
    }
    .offset(y: -CGFloat(current) * type.lineHeight)
    .frame(width: width, height: type.lineHeight, alignment: .top)
    .clipped()
  }
}
