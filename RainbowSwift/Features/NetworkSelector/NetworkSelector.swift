// Port of src/features/network/screens/NetworkSelector.tsx
// Sheet: horizontal inset 8, radius 42; header 66; inner padding 18
// |- Network / Edit; All Networks: height 48, radius 24
// |- pinned networks: two columns, 48 high, gap 12
// `- More Networks / unpinned, search when expanded
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct NetworkSelector: View {
  @Binding var selected: Int?
  var onSelect: (Int?) -> Void
  var preferredNetworks: [BackendNetwork]? = nil
  var allowedNetworks: [Int]? = nil
  var selectorTitle: String? = nil
  @Environment(\.colorScheme) private var colorScheme
  @State private var networks: [BackendNetwork] = (try? BackendNetworksClient.bundledNetworks()) ?? []
  @State private var pinned: [Int] = UserDefaults.standard.array(forKey: "networkSelectorPinned") as? [Int] ?? [8453, 1, 10, 42161, 137]
  @State private var editing = false
  @State private var expanded = false
  @State private var search = ""
  @State private var error = false
  @State private var dragging: Int?
  @State private var bannerDismissedAt = UserDefaults.standard.double(forKey: "customizeNetworksBannerDismissedAt")

  private var showBanner: Bool { Date().timeIntervalSince1970 - bannerDismissedAt > 14 * 24 * 60 * 60 }

  private var sorted: [BackendNetwork] { networks.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
  private var pinnedNetworks: [BackendNetwork] { pinned.compactMap { id in networks.first { $0.id == id } } }
  private var unpinnedNetworks: [BackendNetwork] { sorted.filter { !pinned.contains($0.id) } }
  private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

  var body: some View {
    if let allowedNetworks {
      VStack(spacing: 0) {
        RText(selectorTitle ?? L.t("network_selector.network"), .title20, weight: .heavy)
          .frame(maxWidth: .infinity).frame(height: 66)
        ScrollView {
          grid(networks.filter { allowedNetworks.contains($0.id) })
            .padding(.bottom, 18)
        }.scrollIndicators(.hidden)
      }
      .padding(.horizontal, 18)
      .background(RColor.surfacePrimaryElevated)
      .presentationDragIndicator(.visible)
      .task { await load() }
    } else if let preferredNetworks {
      preferredSelector(preferredNetworks)
    } else {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        RText(L.t("network_selector.network"), .title20, weight: .heavy)
        Spacer()
      }
      .overlay(alignment: .trailing) {
        Button(L.t(editing ? "button.done" : "network_selector.edit")) {
          editing.toggle()
          if editing { search = ""; dismissBanner() }
          else { save() }
        }
          .font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.label)
          .padding(.horizontal, 10).frame(height: 28)
          .background(RColor.fill, in: Capsule()).buttonStyle(.pressAnimation())
      }
      .frame(height: 66)
      if showBanner && !editing {
        HStack(spacing: 12) {
          RText("􀍱", RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .heavy), color: Color(hex: 0x268FFF))
            .frame(width: 36, height: 36)
            .background(Color(hex: 0x268FFF).opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
          VStack(alignment: .leading, spacing: 10) {
            RText(L.t("network_selector.customize_networks_banner.title"), .sub15, weight: .heavy, token: .secondary80)
            (Text(L.t("network_selector.customize_networks_banner.tap_the") + " ")
             + Text(L.t("network_selector.edit")).foregroundColor(Color(hex: 0x268FFF))
             + Text(" " + L.t("network_selector.customize_networks_banner.button_to_set_up")))
              .font(.custom(RainbowWeight.semibold.rawValue, size: 13))
              .foregroundStyle(RColor.labelTertiary)
          }
          Spacer(minLength: 0)
          Button { dismissBanner() } label: {
            RText("􀆄", .caption13, weight: .heavy, token: .labelQuaternary).frame(width: 44, height: 44)
          }
        }
        .padding(.horizontal, 16).frame(height: 68)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
      }
      ScrollView {
        VStack(spacing: 14) {
          Button { choose(nil) } label: {
            HStack { RText(L.t("network_selector.all_networks"), .body17Semibold); Spacer() }
              .padding(.horizontal, 12).frame(height: 48)
              .background(selected == nil ? RColor.fill : RColor.separatorSecondary, in: Capsule())
          }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          if expanded && !editing {
            TextField(L.t("network_selector.search"), text: $search).textInputAutocapitalization(.never)
              .padding(12).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
          }
          if !search.isEmpty {
            grid(sorted.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.label.localizedCaseInsensitiveContains(search) })
          } else {
            grid(pinnedNetworks)
            if !unpinnedNetworks.isEmpty || editing {
              if editing {
                RText(L.t("network_selector.drag_to_rearrange"), .body17Semibold, weight: .bold, token: .labelTertiary)
                  .frame(maxWidth: .infinity).frame(height: 68)
              } else {
                Button { expanded.toggle() } label: {
                  HStack { Spacer(); RText(L.t(expanded ? "network_selector.show_less" : "network_selector.show_more"), .sub15Semibold); if !expanded { Text("\(unpinnedNetworks.count)") }; Spacer() }
                    .frame(height: 48).foregroundStyle(RColor.secondary80)
                    .background(RColor.separatorSecondary, in: Capsule())
                }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
              if expanded || editing {
                grid(unpinnedNetworks)
                if editing && unpinnedNetworks.isEmpty {
                  RText(L.t("network_selector.drop_here_to_unpin"), .body17Semibold, weight: .bold, token: .labelTertiary)
                    .frame(maxWidth: .infinity).frame(height: 48)
                    .background(RColor.fill, in: Capsule())
                    .onDrop(of: [.plainText], delegate: NetworkDropDelegate(target: nil, pinnedSection: false, pinned: $pinned, dragging: $dragging))
                }
              }
            }
          }
          if error {
            Button("Unable to load networks. Try again") { Task { await load() } }
              .foregroundStyle(RColor.Legacy.appleBlue)
          }
        }.padding(.bottom, 18)
      }
    }
    .padding(.horizontal, 18)
    .background(RColor.surfacePrimaryElevated)
    .presentationDragIndicator(.visible)
    .task { await load() }
    .onDisappear { save() }
    }
  }

  private func preferredSelector(_ available: [BackendNetwork]) -> some View {
    let supported = available.filter { $0.testnet != true }
    let favorites = pinned.compactMap { id in supported.first { $0.id == id } }
    let remainder = supported.filter { !pinned.contains($0.id) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    let ordered = favorites + remainder
    let height = UIScreen.main.bounds.height
    let topInset = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    let rows = max(1, Int((height * 0.875 - topInset - 66 - 76 - 68) / 60) - 1)
    let visibleCount = min(ordered.count, rows * 2)
    let visible = Array(ordered.prefix(expanded ? ordered.count : visibleCount))
    let firstCount = min(visible.count, max(6, ((favorites.count + 1) / 2) * 2))
    return VStack(spacing: 0) {
      RText(L.t("expanded_state.swap_details_v2.preferred_network"), .title20, weight: .heavy)
        .frame(maxWidth: .infinity).frame(height: 66)
      ScrollView {
        VStack(spacing: 0) {
          Button { choose(nil) } label: {
            RText(L.t("expanded_state.swap_details_v2.automatic"), .body17, weight: .bold)
              .frame(maxWidth: .infinity).frame(height: 48)
              .overlay(alignment: .leading) {
                RText("􀒙", RainbowType(size: 23, lineHeight: 28, tracking: 0, weight: .bold), token: .labelSecondary)
                  .padding(.leading, 20)
              }
              .background(selected == nil ? RColor.fill : RColor.fill.opacity(0.1), in: Capsule())
              .overlay(Capsule().stroke(RColor.labelSecondary.opacity(selected == nil ? 0.16 : 0.02), lineWidth: 4.0 / 3.0))
          }.buttonStyle(.pressAnimation(scaleTo: 0.94))
          .padding(.top, 14).padding(.bottom, 28)
          preferredGrid(Array(visible.prefix(firstCount)))
          if visible.count > firstCount {
            Color.clear.frame(height: 72)
            preferredGrid(Array(visible.dropFirst(firstCount)))
          }
          if ordered.count > visibleCount {
            Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { expanded.toggle() } } label: {
              HStack(spacing: 8) {
                if !expanded {
                  RText("\(ordered.count - visibleCount)", .sub15, weight: .bold, token: .labelQuaternary)
                    .frame(width: 24, height: 24).background(RColor.fill.opacity(0.1), in: Circle())
                }
                RText(L.t(expanded ? "network_selector.show_less" : "network_selector.show_more"), .body17, weight: .bold, token: .labelQuaternary)
                RText(expanded ? "􀆇" : "􀆈", .caption13, weight: .heavy, token: .labelQuaternary)
                  .frame(width: 16)
              }.frame(maxWidth: .infinity).frame(height: 68)
            }.buttonStyle(.pressAnimation(scaleTo: 0.925))
          }
        }
        .padding(.bottom, 18)
      }.scrollIndicators(.hidden)
    }
    .padding(.horizontal, 18)
    .frame(maxHeight: height * 0.875 - topInset - 10)
    .background(colorScheme == .dark ? Color(hex: 0x191A1C) : RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(RColor.separatorSecondary, lineWidth: 4.0 / 3.0))
    .overlay(alignment: .top) {
      Capsule().fill(RColor.secondary60.opacity(0.4)).frame(width: 36, height: 5).padding(.top, 6)
    }
    .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
  }

  private func preferredGrid(_ items: [BackendNetwork]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items, id: \.id) { network in
        Button { choose(network.id) } label: {
          RText(network.label, .body17, weight: .bold, numberOfLines: 1, align: .center)
            .padding(.leading, 24).frame(maxWidth: .infinity).frame(height: 48)
            .overlay(alignment: .leading) {
              AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in image.resizable().scaledToFit() } placeholder: { Circle().fill(RColor.fill) }
                .frame(width: 24, height: 24).clipShape(Circle()).padding(.leading, 12)
            }
            .background(RColor.fill.opacity(selected == network.id ? 0.3 : 0.06), in: Capsule())
            .overlay(Capsule().stroke(RColor.separatorSecondary.opacity(0.1), lineWidth: 4.0 / 3.0))
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }
  }

  private func grid(_ items: [BackendNetwork]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items, id: \.id) { network in
        Button {
          if !editing && allowedNetworks == nil { choose(network.id) }
        } label: {
          HStack(spacing: 8) {
            AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in image.resizable().scaledToFit() } placeholder: { Circle().fill(RColor.fill) }
              .frame(width: 24, height: 24).clipShape(Circle())
            RText(network.label, .sub15Semibold, numberOfLines: 1)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 12).frame(height: 48)
          .foregroundStyle(RColor.label)
          .background(selected == network.id ? RColor.fill : RColor.separatorSecondary, in: Capsule())
        }
        .disabled(allowedNetworks != nil)
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
        .onDrag {
          guard editing, !(pinned.count == 1 && pinned.contains(network.id)) else { return NSItemProvider() }
          dragging = network.id
          return NSItemProvider(object: String(network.id) as NSString)
        }
        .onDrop(of: [.plainText], delegate: NetworkDropDelegate(target: network.id, pinnedSection: pinned.contains(network.id), pinned: $pinned, dragging: $dragging))
      }
    }
  }

  private func choose(_ id: Int?) { selected = id; onSelect(id) }
  private func save() { UserDefaults.standard.set(pinned, forKey: "networkSelectorPinned") }
  private func dismissBanner() {
    bannerDismissedAt = Date().timeIntervalSince1970
    UserDefaults.standard.set(bannerDismissedAt, forKey: "customizeNetworksBannerDismissedAt")
  }
  private func load() async {
    do { networks = try await BackendNetworksClient().fetchNetworks(); error = false }
    catch { self.error = true }
  }
}

private struct NetworkDropDelegate: DropDelegate {
  let target: Int?
  let pinnedSection: Bool
  @Binding var pinned: [Int]
  @Binding var dragging: Int?

  func dropEntered(info: DropInfo) {
    guard let id = dragging, id != target else { return }
    if pinnedSection {
      if let old = pinned.firstIndex(of: id) {
        guard let target, let destination = pinned.firstIndex(of: target) else { return }
        pinned.move(fromOffsets: IndexSet(integer: old), toOffset: destination > old ? destination + 1 : destination)
      } else {
        pinned.append(id)
      }
    } else if pinned.count > 1 {
      pinned.removeAll { $0 == id }
    }
  }

  func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
  func performDrop(info: DropInfo) -> Bool {
    dragging = nil
    return true
  }
}
