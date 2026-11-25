import SwiftUI
import UIKit

// MARK: - GenericCard (src/components/cards/GenericCard.tsx)
//
// ButtonPressAnimation scaleTo 0.96 (only when onPress)
// └── Box (LinearGradient; background accent if color else surfacePrimaryElevated)
//     width: square → SQUARE_CARD_SIZE ((deviceWidth - 60) / 2), stretch → full
//     height: square → SQUARE_CARD_SIZE, stretch → content
//     borderRadius 24, padding 20 (default), shadow "18px" / "18px accent" unless ignoreShadow,
//     borderWidth 1 when borderColor.
struct GenericCard<Content: View>: View {
  enum CardType { case square, stretch }

  let type: CardType
  var color: Color?
  var gradient: LinearGradient?
  var borderColor: Color?
  var padding: CGFloat = 20
  var ignoreShadow = false
  var onPress: (() -> Void)?
  @ViewBuilder let content: () -> Content

  static var squareCardSize: CGFloat { (UIScreen.main.bounds.width - 60) / 2 }

  var body: some View {
    if let onPress {
      Button(action: onPress) { card }
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
    } else {
      card
    }
  }

  private var card: some View {
    content()
      .padding(padding)
      .frame(
        width: type == .square ? Self.squareCardSize : nil,
        height: type == .square ? Self.squareCardSize : nil,
        alignment: .topLeading
      )
      .frame(maxWidth: type == .stretch ? .infinity : nil, alignment: .topLeading)
      .background {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
          .fill(color ?? RColor.surfacePrimaryElevated)
          .overlay {
            if let gradient {
              RoundedRectangle(cornerRadius: 24, style: .continuous).fill(gradient)
            }
          }
          .rainbowShadow(ignoreShadow ? [] : RShadow.s18)
      }
      .overlay {
        if let borderColor {
          RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(borderColor, lineWidth: 1)
        }
      }
  }
}

// MARK: - IconOrb (src/components/cards/reusables/IconOrb.tsx)
//
// 36×36 circle, background accent, centered Text (default 17pt bold, color label),
// shadow "18px accent" / "18px" when shadowColor is set.
struct IconOrb: View {
  static let size: CGFloat = 36

  let color: Color
  let icon: String
  var hasShadow = false
  var textType: RainbowType = .body17
  var textWeight: RainbowWeight = .bold
  var borderColor: Color?
  var borderWidth: CGFloat = 0

  var body: some View {
    ZStack {
      Circle().fill(color)
      RText(icon, textType, weight: textWeight, color: RColor.label, align: .center)
    }
    .frame(width: Self.size, height: Self.size)
    .overlay {
      if let borderColor { Circle().strokeBorder(borderColor, lineWidth: borderWidth) }
    }
    .rainbowShadow(hasShadow ? RShadow.s18 : [])
  }
}

// MARK: - TintButton (src/components/cards/reusables/TintButton.tsx)
//
// Dark mode: background = accent @ 0.1, text color = accent; light: background accent, text label.
// ButtonPressAnimation scaleTo 0.92, borderRadius 99, height custom, width full unless given,
// Text 15pt bold centered.
struct TintButton: View {
  let title: String
  let accent: Color
  let height: CGFloat
  var width: CGFloat?
  let onPress: () -> Void

  var body: some View {
    Button(action: onPress) {
      RText(title, .sub15, weight: .bold, color: accent, align: .center)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .frame(width: width, height: height)
        .background(RoundedRectangle(cornerRadius: 99, style: .continuous).fill(accent.opacity(0.1)))
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.92))
  }
}

// MARK: - CardRowWrapper (RecyclerAssetList2/cards/CardRowWrapper.tsx)
// Inset horizontal 20, children centered.
struct CardRowWrapper<Content: View>: View {
  @ViewBuilder let content: () -> Content

  var body: some View {
    content()
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 20)
  }
}
