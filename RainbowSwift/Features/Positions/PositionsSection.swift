// Port of src/components/asset-list/RecyclerAssetList2/WrappedPositionsListHeader.tsx
import SwiftUI
import UIKit

struct PositionsSection: View {
  let address: String
  let store: PositionsStore
  @State private var isOpen = false
  @State private var selected: DisplayPosition?
  @State private var safeBottom: CGFloat = 0

  private var sheetHeight: CGFloat {
    guard let selected else { return 0 }
    let counts = [selected.deposits.count, selected.pools.count, selected.borrows.count,
                  selected.rewards.count, selected.stakes.count]
    return 120 + safeBottom + CGFloat(counts.reduce(0) { $0 + ($1 > 0 ? 40 + $1 * 64 : 0) })
  }

  var body: some View {
    Group {
      if let result = store.positions, !result.positions.isEmpty {
        VStack(spacing: 0) {
          Color.clear.frame(height: 10)
          Button {
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.2)) {
              isOpen.toggle()
              Preference<Bool>.positionsOpen(address).set(isOpen)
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
      isOpen = Preference<Bool>.positionsOpen(address).value
    }
    .background {
      GeometryReader { geometry in
        Color.clear
          .onAppear { safeBottom = max(geometry.safeAreaInsets.bottom, UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.bottom ?? 0) }
          .onChange(of: geometry.safeAreaInsets.bottom) { _, value in
            safeBottom = max(value, UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets.bottom ?? 0)
          }
      }
    }
    .panModalSheet(item: $selected, longFormHeight: .fixed(sheetHeight),
                   background: RColor.surfaceSecondaryElevated, showsHandle: true,
                   handleStyle: .sheet) { position in PositionSheet(position: position) }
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
    GenericCard(color: color.opacity(0.04), borderColor: color.opacity(0.02), padding: 16, onPress: onPress) {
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
