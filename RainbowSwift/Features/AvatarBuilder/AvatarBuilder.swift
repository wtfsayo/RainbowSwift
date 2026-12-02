// Port of src/screens/AvatarBuilder.js
// AvatarBuilder: transparent backdrop, top = safe area + 44 + 60 + 2 + 4
// ├── color row top 15, bottom 16, horizontal 10; 40x42 cells, 24 circle, 38 ring / 3 stroke
// └── emoji sheet radius 20, height floor((screenHeight / 13)^1.5), seven columns, sticky titles
//     └── floating category tabs 276x38, bottom 24, selected gradient; scroll follows category
import SwiftUI
import UIKit

struct AvatarBuilder: View {
  @Binding var emoji: String
  @Binding var colorIndex: Int
  var onChange: (String, Int) -> Void
  var onClose: () -> Void
  @State private var category = 0
  @State private var scrollOffset: CGFloat = 0
  @State private var sectionPositions: [Int: CGFloat] = [:]

  private let sections: [(String, String, CGFloat)] = [
    ("smileys", "EmojiSmileys", 138), ("animals", "EmojiAnimals", 143),
    ("food", "EmojiFood", 109), ("activities", "EmojiActivities", 87),
    ("travel", "EmojiTravel", 132), ("objects", "EmojiObjects", 75),
    ("symbols", "EmojiSymbols", 79), ("flags", "EmojiFlags", 57)
  ]
  private static let emojis: [String: [String]] = {
    guard let url = Bundle.main.url(forResource: "emojisByCategory", withExtension: "json") else {
      Log.error("[avatar] Emoji resource is missing")
      return [:]
    }
    do {
      let categories = try JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: url))
      if !(0..<8).allSatisfy({ categories[String($0)] != nil }) {
        Log.error("[avatar] Emoji resource is missing categories")
      }
      return categories
    } catch {
      Log.error("[avatar] Failed to load emoji resource: \(error.localizedDescription)")
      return [:]
    }
  }()

  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .top) {
        Color.clear.ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: onClose)
        VStack(spacing: 0) {
          ScrollViewReader { colorProxy in
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 0) {
                ForEach(RColor.avatarPalette.indices, id: \.self) { index in
                  Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    colorIndex = index
                    onChange(emoji, index)
                  } label: {
                    Circle().fill(RColor.avatarPalette[index]).frame(width: 24, height: 24)
                      .shadow(color: RColor.shellBlackAlpha0_2, radius: 5, x: 0, y: 4)
                      .frame(width: 40, height: 42)
                  }
                  .buttonStyle(.pressAnimation(scaleTo: 0.7))
                  .accessibilityLabel("Color \(index + 1)")
                  .id(index)
                }
              }
              .overlay(alignment: .leading) {
                Circle().stroke(RColor.avatarPalette[colorIndex], lineWidth: 3)
                  .frame(width: 38, height: 38)
                  .offset(x: CGFloat(colorIndex * 40 + 1))
                  .animation(.interpolatingSpring(mass: 1, stiffness: 600, damping: 38, initialVelocity: 0), value: colorIndex)
                  .allowsHitTesting(false)
              }
              .padding(.horizontal, 10)
            }
            .onAppear { colorProxy.scrollTo(colorIndex, anchor: .center) }
          }
          .frame(height: 42).padding(.top, 15).padding(.bottom, 16)
          ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
              ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                  if Self.emojis.isEmpty {
                    RText("Unable to load emoji", .sub15, token: .labelSecondary).padding(20)
                  }
                  ForEach(sections.indices, id: \.self) { index in
                    Section {
                      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                        ForEach((Self.emojis[String(index)] ?? []).indices, id: \.self) { itemIndex in
                          let item = Self.emojis[String(index)]![itemIndex]
                          Button { emoji = item; UISelectionFeedbackGenerator().selectionChanged(); onChange(item, colorIndex) } label: {
                            Text(item).font(.system(size: ceil(geo.size.width / 7) - 15))
                              .frame(maxWidth: .infinity).frame(height: (geo.size.width - 20) / 7)
                          }.buttonStyle(.plain)
                        }
                      }
                    } header: {
                      RText(L.t("avatar_builder.emoji_categories.\(sections[index].0)").uppercased(), .caption13, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.5))
                        .padding(.leading, 19).padding(.trailing, 9)
                        .padding(.top, 15.25).padding(.bottom, 3.75)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white)
                        .background(GeometryReader { position in
                          Color.clear.preference(key: AvatarSectionPositions.self, value: [index: position.frame(in: .named("emojiScroll")).minY])
                        })
                        .id(index)
                    }
                  }
                  Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 10)
                .background(GeometryReader { position in
                  Color.clear.preference(key: AvatarScrollOffset.self, value: position.frame(in: .named("emojiScroll")).minY)
                })
              }
              .coordinateSpace(name: "emojiScroll")
              .onPreferenceChange(AvatarScrollOffset.self) { scrollOffset = $0 }
              .onPreferenceChange(AvatarSectionPositions.self) { positions in
                sectionPositions = positions
                if let current = positions.filter({ $0.value <= 0 }).max(by: { $0.key < $1.key })?.key {
                  category = current
                } else if let first = positions.min(by: { $0.key < $1.key })?.key {
                  category = first
                }
              }
              if scrollOffset < 0 {
                VStack {
                  RText(L.t("avatar_builder.emoji_categories.\(sections[category].0)").uppercased(), .caption13, weight: .semibold, color: RColor.Legacy.blueGreyDark.opacity(0.5))
                    .padding(.horizontal, 7).padding(.top, 3.25).padding(.bottom, 3.75)
                    .frame(width: sections[category].2, alignment: .leading)
                    .background(RColor.shellWhiteAlpha0_7)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                    .padding(.leading, 12).padding(.top, 12)
                  Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // EmojiSelector.tsx:155-169; EmojisStickyListItem.tsx:22-27
                .opacity(Double(min(1, max(0, (sectionPositions[category + 1] ?? 40) / 40))))
                .allowsHitTesting(false)
              }
              HStack(spacing: 0) {
                ForEach(sections.indices, id: \.self) { index in
                  Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    category = index
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(index, anchor: .top) }
                  } label: {
                    Group {
                      if category == index {
                        // src/components/icons/svg/EmojiActivitiesIcon.js:9-12, SVG gradient stops.
                        RadialGradient(stops: [
                          .init(color: Color(srgbHex: 0xFFB114), location: 0),
                          .init(color: Color(srgbHex: 0xFF54BB), location: 0.635417),
                          .init(color: Color(srgbHex: 0x00F0FF), location: 1)
                        ], center: .trailing, startRadius: 0, endRadius: 32.42)
                          .mask(Image(sections[index].1).resizable().frame(width: 30, height: 30))
                      } else {
                        Image(sections[index].1).resizable().renderingMode(.template)
                          .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.4))
                      }
                    }
                      .frame(width: 30, height: 30)
                      .frame(maxWidth: .infinity).frame(height: 30)
                      .background {
                        if category == index {
                          // src/components/avatar-builder/TabBar.tsx:40-42, expo-linear-gradient.
                          LinearGradient(colors: [Color(srgbHex: 0x00F0FF), Color(srgbHex: 0xFF54BB), Color(srgbHex: 0xFFB114)], startPoint: .leading, endPoint: .trailing)
                            .opacity(0.1).clipShape(Circle())
                        }
                      }
                  }.buttonStyle(.pressAnimation(scaleTo: 0.75)).accessibilityLabel(L.t("avatar_builder.emoji_categories.\(sections[index].0)"))
                }
              }
              .padding(4).frame(width: 276, height: 38)
              .background(RColor.surfacePrimary, in: Capsule())
              .rainbowShadow(RShadow.s12)
              .padding(.bottom, 24)
            }
          }
          .frame(height: floor(pow(UIScreen.main.bounds.height / 13, 1.5)))
          .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 20))
          .clipShape(RoundedRectangle(cornerRadius: 20))
        }
        .padding(.top, geo.safeAreaInsets.top + 110)
      }
      .ignoresSafeArea()
    }
  }
}

private struct AvatarSectionPositions: PreferenceKey {
  static var defaultValue: [Int: CGFloat] = [:]
  static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

private struct AvatarScrollOffset: PreferenceKey {
  static var defaultValue: CGFloat = 0
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
