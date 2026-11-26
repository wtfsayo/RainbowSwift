import SwiftUI
import UIKit

// Port of src/components/animated-number/AnimatedNumber.tsx.
// AnimatedNumber.tsx:59-62 and animationConfigs.ts:78-80 make the number transition immediate in IS_TEST.
struct AnimatedNumber: View {
  let value: String
  let type: RainbowType
  var weight: RainbowWeight = .heavy
  var color: Color?
  var disabled = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.rainbowAccentColor) private var accent

  var body: some View {
    let color = color ?? RForeground.label.resolve(mode: colorMode ?? (colorScheme == .dark ? .dark : .light), accent: accent)
    if disabled || reduceMotion || AppEnvironment.isTest {
      RText(value, type, weight: weight, color: color, numberOfLines: 1)
    } else {
      let characters = Array(value)
      HStack(spacing: 0) {
        ForEach(Array(characters.indices.reversed()), id: \.self) { index in
          let character = characters[characters.count - index - 1]
          if let digit = character.asciiValue, digit >= 48, digit <= 57 {
            RollingNumberDigit(digit: Int(digit - 48), type: type, weight: weight, color: color)
          } else {
            Text(String(character))
              .font(.custom(weight.rawValue, size: type.size))
              .tracking(type.tracking)
              .foregroundStyle(color)
              .frame(height: type.lineHeight)
          }
        }
      }
      .mask {
        LinearGradient(stops: [
          .init(color: .clear, location: 0),
          .init(color: .white, location: 0.1),
          .init(color: .white, location: 0.9),
          .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom)
      }
      .modifier(CapsizeTrim(size: type.size, lineHeight: type.lineHeight))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(value)
    }
  }
}

private struct RollingNumberDigit: View {
  let digit: Int
  let type: RainbowType
  let weight: RainbowWeight
  let color: Color
  @State private var from: Double
  @State private var target: Double
  @State private var progress: Double = 1

  init(digit: Int, type: RainbowType, weight: RainbowWeight, color: Color) {
    self.digit = digit
    self.type = type
    self.weight = weight
    self.color = color
    _from = State(initialValue: Double(digit))
    _target = State(initialValue: Double(digit))
  }

  var body: some View {
    DigitReel(from: from, target: target, progress: progress, type: type, weight: weight, color: color)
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

  var body: some View {
    let position = min(max(progress, 0), 1) * Double(Self.easing.count - 1)
    let index = Int(position)
    let next = min(index + 1, Self.easing.count - 1)
    let eased = Self.easing[index] + (Self.easing[next] - Self.easing[index]) * (position - Double(index))
    let current = from + (target - from) * eased
    let font = UIFont(name: weight.rawValue, size: type.size) ?? .systemFont(ofSize: type.size)
    let width = (String(Int(target)) as NSString).size(withAttributes: [.font: font]).width + type.tracking
    VStack(spacing: 0) {
      ForEach(0..<10) { value in
        Text(String(value))
          .font(.custom(weight.rawValue, size: type.size))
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
