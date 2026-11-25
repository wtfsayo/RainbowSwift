// Port of src/screens/AvatarBuilder.js
// AvatarBuilder: backdrop; color row top 15, bottom 16, horizontal 10
// ├── 40x42 color cells, 24 circle, selected 38 ring / 3 stroke
// └── emoji sheet radius 20, seven columns, horizontal inset 10, iOS tabs
import SwiftUI
import UIKit

struct AvatarBuilder: View {
  @Binding var emoji: String
  @Binding var colorIndex: Int
  var onChange: (String, Int) -> Void
  var onClose: () -> Void
  @State private var category = 0

  private let sections: [(String, String)] = [
    ("Smileys & People", "😀"), ("Animals & Nature", "🐻"),
    ("Food & Drink", "🍔"), ("Activities", "⚽️"),
    ("Travel & Places", "🚗"), ("Objects", "💡"),
    ("Symbols", "❤️"), ("Flags", "🏳️")
  ]
  private static let emojis: [String: [String]] = {
    guard let url = Bundle.main.url(forResource: "emojisByCategory", withExtension: "json"),
          let data = try? Data(contentsOf: url),
          let categories = try? JSONDecoder().decode([String: [String]].self, from: data)
    else { return [:] }
    return categories
  }()

  var body: some View {
    GeometryReader { geo in
      VStack(spacing: 0) {
        HStack {
          Button("Done", action: onClose).foregroundStyle(Color.blue50)
          Spacer()
          Text(emoji).font(.system(size: 38)).frame(width: 60, height: 60)
            .background(RColor.avatarPalette[colorIndex], in: Circle())
          Spacer()
          Color.clear.frame(width: 40)
        }.padding(.horizontal, 20)
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 0) {
            ForEach(RColor.avatarPalette.indices, id: \.self) { index in
              Button {
                colorIndex = index
                onChange(emoji, index)
              } label: {
                Circle().fill(RColor.avatarPalette[index]).frame(width: 24, height: 24)
                  .frame(width: 38, height: 38)
                  .overlay(Circle().stroke(index == colorIndex ? RColor.avatarPalette[index] : .clear, lineWidth: 3))
                  .frame(width: 40, height: 42)
              }.buttonStyle(.pressAnimation(scaleTo: 0.7))
                .accessibilityLabel("Color \(index + 1)")
            }
          }.padding(.horizontal, 10)
        }.padding(.top, 15).padding(.bottom, 16)
        VStack(spacing: 0) {
          ScrollViewReader { proxy in
            ScrollView {
              LazyVStack(alignment: .leading, spacing: 0) {
                if Self.emojis.isEmpty {
                  RText("Unable to load emoji", .sub15, color: RColor.labelSecondary)
                    .padding(20)
                }
                ForEach(sections.indices, id: \.self) { index in
                  RText(sections[index].0, .caption13, weight: .bold, color: RColor.labelTertiary)
                    .frame(height: 35).id(index)
                  LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach((Self.emojis[String(index)] ?? []).indices, id: \.self) { itemIndex in
                      let item = Self.emojis[String(index)]![itemIndex]
                      Button { emoji = item; UISelectionFeedbackGenerator().selectionChanged(); onChange(item, colorIndex) } label: {
                        Text(item).font(.system(size: ceil(geo.size.width / 7) - 15))
                          .frame(maxWidth: .infinity).frame(height: (geo.size.width - 20) / 7)
                      }.buttonStyle(.plain)
                    }
                  }
                }
              }.padding(.horizontal, 10)
            }
            HStack(spacing: 0) {
              ForEach(sections.indices, id: \.self) { index in
                Button { category = index; withAnimation { proxy.scrollTo(index, anchor: .top) } } label: {
                  Text(sections[index].1).frame(maxWidth: .infinity).frame(height: 44)
                    .opacity(category == index ? 1 : 0.5)
                }.accessibilityLabel(sections[index].0)
              }
            }
          }
        }
        .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 20))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .background(RColor.surfaceSecondary.ignoresSafeArea())
    }
  }
}
