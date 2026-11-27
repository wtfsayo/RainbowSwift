// Port of src/components/asset-list/RecyclerAssetList2/WrappedPositionsListHeader.tsx
// Header (height 48, inset 19): title 22 heavy, collapsed total 20 regular, caret 8x18.
// Two-column positions: outer inset 19, gap 16, cards height 117, padding 16, radius 24.
// Card: dapp icon 32 and up to five 16pt asset icons; gap 16, title 15 bold, value 17 semibold.
import SwiftUI

struct PositionsSection: View {
  let address: String
  let store: PositionsStore
  @State private var isOpen = false
  @State private var selected: DisplayPosition?

  var body: some View {
    Group {
      if let result = store.positions, !result.positions.isEmpty {
        VStack(spacing: 0) {
          Color.clear.frame(height: 10)
          Button {
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.2)) {
              isOpen.toggle()
              UserDefaults.standard.set(isOpen, forKey: "positions-open-" + address)
            }
          } label: {
            HStack(spacing: 8) {
              RText(L.t("account.tab_positions"), .heading22, weight: .heavy)
              Spacer()
              if !isOpen { RText(result.totals.total.display, .title20, weight: .regular) }
              Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 8, height: 18)
                .rotationEffect(.degrees(isOpen ? 90 : 0))
                .foregroundStyle(RColor.Legacy.dark).offset(x: -5, y: -1)
            }
            .padding(.horizontal, 19)
            .frame(height: 48)
            .contentShape(Rectangle())
          }
          .buttonStyle(.pressAnimation(scaleTo: 1.05))
          if isOpen {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 0) {
              ForEach(result.positions) { position in
                PositionCard(position: position) { selected = position }.frame(height: 130)
              }
            }
            .padding(.horizontal, 19)
          }
        }
      }
    }
    .task(id: address) {
      isOpen = UserDefaults.standard.bool(forKey: "positions-open-" + address)
    }
    .sheet(item: $selected) { position in PositionSheet(position: position) }
  }
}

private struct PositionCard: View {
  let position: DisplayPosition
  let onPress: () -> Void
  @Environment(\.colorScheme) private var colorScheme

  private var color: Color {
    let fallback: Color = colorScheme == .dark ? .white : .white10
    guard let value = position.dapp?.colors?.primary, !value.isEmpty else {
      let hex = (position.dapp?.colors?.fallback ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
      return UInt32(hex, radix: 16).map(Color.init(hex:)) ?? fallback
    }
    let hex = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    return UInt32(hex, radix: 16).map(Color.init(hex:)) ?? fallback
  }
  private var tokens: [PlatformAsset] {
    var seen = Set<String>()
    let assets = (position.deposits + position.pools + position.stakes + position.borrows)
      .flatMap(\.underlying).map(\.asset) + position.rewards.map(\.asset)
    return assets.filter { seen.insert($0.symbol).inserted }.prefix(5).map { $0 }
  }
  var body: some View {
    GenericCard(type: .stretch, color: color.opacity(0.04), borderColor: color.opacity(0.02), padding: 16, onPress: onPress) {
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          AsyncImage(url: position.dapp?.iconUrl.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
          } placeholder: { color }
          .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 10))
          Spacer(minLength: 0)
          HStack(spacing: -4) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
              RainbowCoinIcon(icon: token.iconUrl.flatMap(URL.init(string:)), symbol: token.symbol, size: 16)
            }
          }
        }
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 4) {
            RText(position.dappName.replacingOccurrences(of: "-", with: " ").lowercased().prefix(1).uppercased() + position.dappName.replacingOccurrences(of: "-", with: " ").lowercased().dropFirst(), .sub15, weight: .bold, color: color, numberOfLines: 1)
            let count = position.deposits.count + position.pools.count + position.stakes.count + position.borrows.count + position.rewards.count
            if count > 1 {
              RText(String(count), .sub15, weight: .semibold, color: color)
                .padding(5.5)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(color.opacity(0.05), lineWidth: 2))
                .padding(.vertical, -11)
            }
          }
          RText(position.totals.total.display, .body17, weight: .semibold, numberOfLines: 1)
        }
      }
      .frame(height: 85, alignment: .top)
    }
    .frame(height: 117)
  }
}
