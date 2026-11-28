// Port of src/systems/funding/components/WithdrawalScreen.tsx
// Components of the funding withdrawal screen (src/systems/funding/components): WithdrawalScreen.tsx slider (perps
// SliderWithLabels with `[USDC icon] Withdrawing 25%` + Max), shared/ChainSelectorButton.tsx, and the network chooser
// (features/network/screens/NetworkSelector.tsx with `allowedNetworks`, `canEdit: false`, `canSelectAllNetworks: false`).
import SwiftUI
import UIKit


// MARK: - Chain selector

/// ChainSelectorButton: accent 10% fill with a 2.5pt accent 6% stroke, radius 16, chain badge + label + chevron.
struct PolymarketWithdrawalChainButton: View {
  let network: BackendNetwork?
  let accent: Color
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        AsyncImage(url: network?.icons?.badgeURL.flatMap(URL.init(string:))) { image in
          image.resizable().scaledToFit()
        } placeholder: {
          Circle().fill(RColor.fill)
        }
        .frame(width: 24, height: 24).clipShape(Circle())
        HStack(spacing: 6) {
          RText(network?.label ?? "", .body17, weight: .heavy, token: .label, numberOfLines: 1)
          RText("\u{100188}", .sub15, weight: .heavy, color: accent).frame(width: 16).offset(y: 1)
        }
      }
      .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 8)
      .background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(accent.opacity(0.06), lineWidth: 2.5))
    }
    .buttonStyle(.pressAnimation(scaleTo: 0.9))
    .disabled(network == nil)
    .accessibilityIdentifier("withdrawal-chain-selector")
  }
}

// MARK: - Network chooser

/// NetworkSelector restricted to the chains the withdrawal token exists on: pinned networks first (user order), then
/// the remaining networks under "Show more".
struct PolymarketWithdrawalNetworkPicker: View {
  let networks: [BackendNetwork]
  let selected: Int
  let onSelect: (Int) -> Void
  @State private var expanded = false

  private var pinnedIDs: [Int] { Preference<[Int]>.networkSelectorPinned.value }
  private var pinned: [BackendNetwork] { pinnedIDs.compactMap { id in networks.first { $0.id == id } } }
  private var unpinned: [BackendNetwork] {
    networks.filter { !pinnedIDs.contains($0.id) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
  private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        RText(L.t("network_selector.network"), .title20, weight: .heavy)
        Spacer()
      }
      .frame(height: 66)
      ScrollView {
        VStack(spacing: 14) {
          grid(pinned)
          if !unpinned.isEmpty {
            Button { expanded.toggle() } label: {
              HStack {
                Spacer()
                RText(L.t(expanded ? "network_selector.show_less" : "network_selector.show_more"), .sub15Semibold)
                if !expanded { Text("\(unpinned.count)") }
                Spacer()
              }
              .frame(height: 48).foregroundStyle(RColor.secondary80)
              .background(RColor.separatorSecondary, in: Capsule())
            }
            .buttonStyle(.pressAnimation(scaleTo: 0.96))
            if expanded { grid(unpinned) }
          }
        }.padding(.bottom, 18)
      }
    }
    .padding(.horizontal, 18)
    .background(RColor.surfacePrimaryElevated)
    .presentationDragIndicator(.visible)
  }

  private func grid(_ items: [BackendNetwork]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items, id: \.id) { network in
        Button { onSelect(network.id) } label: {
          HStack(spacing: 8) {
            AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in
              image.resizable().scaledToFit()
            } placeholder: {
              Circle().fill(RColor.fill)
            }
            .frame(width: 24, height: 24).clipShape(Circle())
            RText(network.label, .sub15Semibold, numberOfLines: 1)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 12).frame(height: 48)
          .foregroundStyle(RColor.label)
          .background(selected == network.id ? RColor.fill : RColor.separatorSecondary, in: Capsule())
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }
  }
}
