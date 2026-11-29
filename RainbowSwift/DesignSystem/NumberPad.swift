import SwiftUI
import UIKit

// Port of src/components/number-pad/{NumberPad,NumberPadKey}.tsx and
// src/__swaps__/screens/Swap/components/SwapNumberPad.tsx.
enum NumberPadKey: Hashable {
  case digit(Int), decimal, backspace
}

struct NumberPadStyle {
  var height: CGFloat = 218
  var repeatDelay: UInt64 = 400_000_000
  var repeatInterval: UInt64 = 100_000_000
  static let standard = NumberPadStyle()
}

struct NumberPad: View {
  var style: NumberPadStyle = .standard
  var decimalEnabled: Bool = true
  let onKey: (NumberPadKey) -> Void

  private let rows: [[NumberPadKey]] = [
    [.digit(1), .digit(2), .digit(3)],
    [.digit(4), .digit(5), .digit(6)],
    [.digit(7), .digit(8), .digit(9)],
    [.decimal, .digit(0), .backspace],
  ]


  var body: some View {
    VStack(spacing: 6) {
      ForEach(rows.indices, id: \.self) { row in
        HStack(spacing: 6) {
          ForEach(rows[row], id: \.self) { key in
            if key == .decimal && !decimalEnabled {
              Color.clear.frame(maxWidth: .infinity).frame(height: 46)
            } else {
              NumberPadKeyView(key: key, style: style, onKey: onKey)
            }
          }
        }
      }
    }
    .padding(.horizontal, 6)
    .frame(height: style.height, alignment: .top)
  }
}

private struct NumberPadKeyView: View {
  let key: NumberPadKey
  let style: NumberPadStyle
  let onKey: (NumberPadKey) -> Void
  @Environment(\.colorMode) private var colorMode
  @Environment(\.colorScheme) private var scheme
  @State private var pressed = false
  @State private var repeatTask: Task<Void, Never>?

  private var transparent: Bool { key == .decimal || key == .backspace }
  private var label: String {
    switch key {
    case .digit(let value): return String(value)
    case .decimal: return "."
    case .backspace: return "\u{10019B}"
    }
  }
  private var identifier: String {
    switch key {
    case .digit(let value): return String(value)
    case .decimal: return "decimal"
    case .backspace: return "backspace"
    }
  }

  var body: some View {
    let dark = colorMode?.isDark ?? (scheme == .dark)
    let fill = dark ? RColor.separatorSecondary : RColor.numberPadLightFill
    let pressedFill = transparent ? fill : (dark ? RColor.separator : Color.white)
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    Button(action: { fire() }) {
      RText(label, key == .backspace ? .heading22 : .heading26, weight: .semibold, align: .center)
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background(shape.fill(pressed ? pressedFill : (transparent ? .clear : fill)))
        .overlay(shape.strokeBorder(!transparent && dark ? RColor.separatorTertiary : .clear, lineWidth: 4 / 3))
        .shadow(color: !transparent && !dark ? RColor.numberPadLightShadow : .clear, radius: 6, x: 0, y: 4)
        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: pressed ? 0.05 : 0.3), value: pressed)
        .scaleEffect(pressed ? 0.95 : 1)
        // NumberPadKey.tsx:58-59; animationConfigs.ts:13,62.
        .animation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.16), value: pressed)
        .contentShape(Rectangle().inset(by: -3))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(key == .backspace ? "Backspace" : label)
    .accessibilityIdentifier("number-pad-key-\(identifier)")
    .highPriorityGesture(DragGesture(minimumDistance: 0)
      .onChanged { _ in
        guard !pressed else { return }
        pressed = true
        fire()
        if key == .backspace {
          // RN NumberPadKey.tsx:23-24,75-85 repeats backspace while held.
          repeatTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: style.repeatDelay)
            while !Task.isCancelled {
              fire()
              try? await Task.sleep(nanoseconds: style.repeatInterval)
            }
          }
        }
      }
      .onEnded { _ in stop() })
    .onDisappear { stop() }
  }

  private func fire() {
    onKey(key)
    UISelectionFeedbackGenerator().selectionChanged()
  }

  private func stop() {
    repeatTask?.cancel()
    repeatTask = nil
    pressed = false
  }
}
