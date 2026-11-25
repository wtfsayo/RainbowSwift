// Port of src/features/network/screens/NetworkSelector.tsx
// Sheet: horizontal inset 8, radius 42; header 66; inner padding 18
// |- Network / Edit; All Networks: height 48, radius 24
// |- pinned networks: two columns, 48 high, gap 12
// `- More Networks / unpinned, search when expanded
import SwiftUI
import UniformTypeIdentifiers

struct NetworkSelector: View {
  @Binding var selected: Int?
  var onSelect: (Int?) -> Void
  @State private var networks: [BackendNetwork] = []
  @State private var pinned: [Int] = UserDefaults.standard.array(forKey: "networkSelectorPinned") as? [Int] ?? [8453, 1, 10, 42161, 137]
  @State private var editing = false
  @State private var expanded = false
  @State private var search = ""
  @State private var error = false

  private var sorted: [BackendNetwork] { networks.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
  private var pinnedNetworks: [BackendNetwork] { pinned.compactMap { id in networks.first { $0.id == id } } }
  private var unpinnedNetworks: [BackendNetwork] { sorted.filter { !pinned.contains($0.id) } }
  private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        RText(L.t("network_selector.network"), .title20, weight: .heavy)
        Spacer()
      }
      .overlay(alignment: .trailing) {
        Button(L.t(editing ? "button.done" : "button.edit")) { editing.toggle(); save() }
          .font(.custom(RainbowWeight.bold.rawValue, size: 14)).foregroundStyle(RColor.label)
          .padding(.horizontal, 10).frame(height: 28)
          .background(RColor.fill, in: Capsule()).buttonStyle(.pressAnimation())
      }
      .frame(height: 66)
      ScrollView {
        VStack(spacing: 14) {
          Button { choose(nil) } label: {
            HStack { RText(L.t("network_selector.all_networks"), .body17Semibold); Spacer(); if selected == nil { Image(systemName: "checkmark") } }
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
            if !unpinnedNetworks.isEmpty {
              Button { expanded.toggle() } label: {
                HStack { Spacer(); RText(L.t(expanded ? "network_selector.show_less" : "network_selector.show_more"), .sub15Semibold); Text("\(unpinnedNetworks.count)"); Spacer() }
                  .frame(height: 48).foregroundStyle(RColor.secondary80)
                  .background(RColor.separatorSecondary, in: Capsule())
              }.buttonStyle(.pressAnimation(scaleTo: 0.96))
              if expanded || editing { grid(unpinnedNetworks) }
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
  }

  private func grid(_ items: [BackendNetwork]) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items, id: \.id) { network in
        Button {
          if editing {
            if pinned.contains(network.id) { pinned.removeAll { $0 == network.id } }
            else { pinned.append(network.id) }
            save()
          } else { choose(network.id) }
        } label: {
          HStack(spacing: 8) {
            AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in image.resizable().scaledToFit() } placeholder: { Circle().fill(RColor.fill) }
              .frame(width: 24, height: 24).clipShape(Circle())
            RText(network.label, .sub15Semibold, numberOfLines: 1)
            Spacer(minLength: 0)
            if editing { Image(systemName: pinned.contains(network.id) ? "minus.circle.fill" : "plus.circle.fill") }
            else if selected == network.id { Image(systemName: "checkmark") }
          }
          .padding(.horizontal, 12).frame(height: 48)
          .foregroundStyle(RColor.label)
          .background(selected == network.id ? RColor.fill : RColor.separatorSecondary, in: Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.96))
      }
    }
  }

  private func choose(_ id: Int?) { selected = id; onSelect(id) }
  private func save() { UserDefaults.standard.set(pinned, forKey: "networkSelectorPinned") }
  private func load() async {
    do { networks = try await BackendNetworksClient().fetchNetworks(); error = false }
    catch { self.error = true }
  }
}
