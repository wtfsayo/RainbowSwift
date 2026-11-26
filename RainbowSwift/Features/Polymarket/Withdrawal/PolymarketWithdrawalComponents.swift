// Port of src/systems/funding/components/WithdrawalScreen.tsx
// Components of the funding withdrawal screen (src/systems/funding/components): WithdrawalScreen.tsx slider (perps
// SliderWithLabels with `[USDC icon] Withdrawing 25%` + Max), shared/ChainSelectorButton.tsx, and the network chooser
// (features/network/screens/NetworkSelector.tsx with `allowedNetworks`, `canEdit: false`, `canSelectAllNetworks: false`).
// The number pad, caret and hold button are the shared Polymarket funding components (PolymarketDepositComponents.swift).
import SwiftUI
import UIKit

// MARK: - Slider

/// SliderWithLabels as WithdrawalScreen configures it: icon, title, percentage, Max (always enabled), 10pt bar (16 while
/// dragging) with a 16pt scrubber. `progress` (0...100) is driven by the flow, so a number pad entry moves the thumb.
struct PolymarketWithdrawalSlider: View {
  let progress: Double
  let accent: Color
  let iconURL: URL?
  let onChange: (Double) -> Void
  let onMax: () -> Void
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        let usable = max(0, width - 16)
        HStack(spacing: 0) {
          RoundedRectangle(cornerRadius: 8).fill(accent.opacity(dragging ? 1 : 0.9)).frame(width: usable * CGFloat(position))
          RoundedRectangle(cornerRadius: 4).fill(RColor.label).frame(width: 4, height: (dragging ? 16 : 10) * 5 / 6).frame(width: 16)
          RoundedRectangle(cornerRadius: 8).fill(RColor.separatorSecondary)
        }
        .frame(height: dragging ? 16 : 10)
        .frame(height: 16)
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
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85)) { dragging = false }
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
    .animation(reduceMotion || dragging ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: progress)
  }
}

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
          Image(systemName: "chevron.down").font(.system(size: 15, weight: .heavy)).foregroundStyle(accent).frame(width: 16)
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

  private var pinnedIDs: [Int] { UserDefaults.standard.array(forKey: "networkSelectorPinned") as? [Int] ?? [8453, 1, 10, 42161, 137] }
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
            if selected == network.id { Image(systemName: "checkmark") }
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
