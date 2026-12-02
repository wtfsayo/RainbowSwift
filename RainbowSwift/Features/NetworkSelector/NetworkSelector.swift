// Port of src/features/network/screens/NetworkSelector.tsx
import SwiftUI
import UniformTypeIdentifiers
import UIKit

extension Preference where Value == [Int] {
  static var networkSelectorPinned: Self { Self(key: "networkSelectorPinned", defaultValue: [8453, 1, 10, 42161, 137]) }
}

extension Preference where Value == Double {
  static var customizeNetworksBannerDismissedAt: Self { Self(key: "customizeNetworksBannerDismissedAt", defaultValue: 0) }
}


struct NetworkSelector: View {
  @Binding var selected: Int?
  var onSelect: (Int?) -> Void
  var preferredNetworks: [BackendNetwork]? = nil
  var allowedNetworks: [Int]? = nil
  var orderAllowedNetworks = false
  var fillPinnedSection = true
  var canEdit = true
  var canSelectAllNetworks: Bool? = nil
  var readOnly = false
  var selectorTitle: String? = nil
  var mastheadAction: AnyView? = nil
  @Environment(\.colorScheme) private var colorScheme
  private var networks: [BackendNetwork] { BackendNetworksStore.shared.networks }
  @State private var pinned: [Int] = Preference<[Int]>.networkSelectorPinned.value
  @State private var editing = false
  @State private var expanded = false
  @State private var search = ""
  @State private var isSearching = false
  @FocusState private var searchFocused: Bool
  @State private var bannerVisible = false
  @State private var error = false
  @State private var dragging: Int?
  @State private var bannerDismissedAt = Preference<Double>.customizeNetworksBannerDismissedAt.value
  @State private var listContentHeight: CGFloat = 0

  private var showBanner: Bool { Date().timeIntervalSince1970 - bannerDismissedAt > 14 * 24 * 60 * 60 }

  private var sorted: [BackendNetwork] { networks.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending } }
  private var pinnedNetworks: [BackendNetwork] { pinned.compactMap { id in networks.first { $0.id == id } } }
  private var unpinnedNetworks: [BackendNetwork] { sorted.filter { !pinned.contains($0.id) } }
  private var searchResults: [BackendNetwork] {
    guard !search.isEmpty else { return pinnedNetworks + unpinnedNetworks }
    return rankedResults(in: sorted, query: search.lowercased())
  }
  private func rankedResults(in networks: [BackendNetwork], query: String) -> [BackendNetwork] {
    networks.filter { $0.label.lowercased().contains(query) }.sorted {
      let firstPrefix = $0.label.lowercased().hasPrefix(query)
      let secondPrefix = $1.label.lowercased().hasPrefix(query)
      return firstPrefix == secondPrefix
        ? $0.label.localizedStandardCompare($1.label) == .orderedAscending
        : firstPrefix
    }
  }
  // NetworkSelector.tsx:244-246: globalColors.white10 (opaque #1B1C1E) dark, globalColors.grey20 light.
  private var chipBackground: Color { colorScheme == .dark ? Color.white10 : RColor.grey20 }
  private var panelHeight: CGFloat {
    let top = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    return UIScreen.main.bounds.height * 0.875 - top
  }
  private func networkColor(_ network: BackendNetwork) -> Color {
    let hex = colorScheme == .dark ? network.colors?.dark : network.colors?.light
    return hex.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }
      .map(Color.init(hex:)) ?? RColor.labelTertiary
  }
  private func selectedBackground(_ tint: Color) -> Color {
    let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
    let surface = UIColor(colorScheme == .dark ? RColor.browserCardNoImage : RColor.surfacePrimary).resolvedColor(with: traits)
    let foreground = UIColor(tint).resolvedColor(with: traits)
    var sr: CGFloat = 0, sg: CGFloat = 0, sb: CGFloat = 0, sa: CGFloat = 0
    var fr: CGFloat = 0, fg: CGFloat = 0, fb: CGFloat = 0, fa: CGFloat = 0
    surface.getRed(&sr, green: &sg, blue: &sb, alpha: &sa)
    foreground.getRed(&fr, green: &fg, blue: &fb, alpha: &fa)
    return Color(red: sr * 0.84 + fr * 0.16, green: sg * 0.84 + fg * 0.16, blue: sb * 0.84 + fb * 0.16)
  }
  private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

  var body: some View {
    if let allowedNetworks {
      let favorites = pinnedNetworks.filter { allowedNetworks.contains($0.id) }
      let remainder = unpinnedNetworks.filter { allowedNetworks.contains($0.id) }
      let ordered = orderAllowedNetworks
        ? allowedNetworks.compactMap { id in networks.first { $0.id == id } }
        : favorites + remainder
      let showAll = canSelectAllNetworks ?? false
      let capacity = max(0, Int((panelHeight - 66 - 68 - (mastheadAction == nil && !showAll ? 0 : 76)) / 60)) * 2
      let initial = fillPinnedSection ? Array(ordered.prefix(capacity)) : favorites
      let excess = fillPinnedSection ? Array(ordered.dropFirst(capacity)) : remainder
      VStack(spacing: 0) {
        RText(selectorTitle ?? L.t("network_selector.network"), .title20, weight: .heavy)
          .frame(maxWidth: .infinity).frame(height: 66)
          .overlay(alignment: .bottom) { RColor.separatorTertiary.frame(height: 1) }
          .overlay(alignment: .trailing) {
            if isSearching {
              Button(L.t("button.cancel")) {
                isSearching = false
                searchFocused = false
                search = ""
              }
              .font(.custom(RainbowWeight.bold.rawValue, size: 17)).foregroundStyle(RColor.blue)
              .shadow(color: RColor.blue.opacity(0.4), radius: 12)
              .padding(.horizontal, 10).frame(height: 28)
              .overlay(Capsule().stroke(RColor.blue.opacity(0.08), lineWidth: 4.0 / 3.0))
              .buttonStyle(.pressAnimation())
            }
          }
        ScrollView {
          VStack(spacing: 0) {
            if isSearching {
              grid(searchResults.filter { allowedNetworks.contains($0.id) })
            } else {
              if showAll {
                allNetworksButton.padding(.bottom, 28)
              }
              if let mastheadAction {
                mastheadAction.padding(.bottom, 28)
              }
              grid(initial, showMoreChip: !expanded && !excess.isEmpty && initial.count % 2 != 0, moreCount: excess.count)
              if !excess.isEmpty {
                if expanded || initial.count % 2 == 0 { moreButton(asChip: false, count: excess.count) }
                if expanded { grid(excess) }
              }
            }
          }.padding(.top, 14).padding(.bottom, 18)
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listContentHeight = $0 }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
          if expanded {
            TextField(L.t("network_selector.search"), text: $search)
              .focused($searchFocused)
              .onChange(of: searchFocused) { _, focused in if focused { isSearching = true } }
              .textInputAutocapitalization(.never)
              .padding(12).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
              .padding(.bottom, 18)
          }
        }
        .frame(height: min(panelHeight - 66, (listContentHeight > 0 ? listContentHeight : panelHeight - 66) + (expanded ? 60 : 0)))
      }
      .padding(.horizontal, 18)
      .networkSelectorPanel(height: panelHeight, colorScheme: colorScheme)
      .task { await load() }
    } else if let preferredNetworks {
      preferredSelector(preferredNetworks)
    } else {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        RText(L.t(editing ? "network_selector.edit" : "network_selector.network"), .title20, weight: .heavy)
        Spacer()
      }
      .overlay(alignment: .trailing) {
        if (!readOnly && canEdit) || isSearching {
          Button(L.t(isSearching ? "button.cancel" : editing ? "button.done" : "network_selector.edit")) {
            if isSearching {
              isSearching = false
              searchFocused = false
              search = ""
            } else {
              withAnimation(.easeOut(duration: 0.2)) {
                editing.toggle()
                if editing { search = ""; dismissBanner() }
                else { save() }
              }
            }
          }
          .font(.custom(RainbowWeight.bold.rawValue, size: 17)).foregroundStyle(RColor.blue)
          .shadow(color: RColor.blue.opacity(0.4), radius: 12)
          .padding(.horizontal, 10).frame(height: 28)
          .overlay(Capsule().stroke(RColor.blue.opacity(0.08), lineWidth: 4.0 / 3.0))
          .buttonStyle(.pressAnimation())
        }
      }
      .frame(height: 66)
      .overlay(alignment: .bottom) { RColor.separatorTertiary.frame(height: 1) }
      ScrollView {
        VStack(spacing: 14) {
          if !editing && !isSearching && (canSelectAllNetworks ?? true) {
            allNetworksButton
          }
          if isSearching {
            grid(searchResults)
          } else {
            grid(pinnedNetworks, showMoreChip: !expanded && !editing && !unpinnedNetworks.isEmpty && pinnedNetworks.count % 2 != 0)
            if !unpinnedNetworks.isEmpty || editing {
              if editing {
                RText(L.t("network_selector.drag_to_rearrange"), .body17Semibold, weight: .bold, token: .labelTertiary)
                  .frame(maxWidth: .infinity).frame(height: 68)
              } else {
                if expanded || pinnedNetworks.count % 2 == 0 {
                  moreButton(asChip: false)
                }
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
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listContentHeight = $0 }
      }
      .scrollIndicators(.hidden)
      .scrollDismissesKeyboard(.interactively)
      .safeAreaInset(edge: .bottom) {
        if expanded && !editing {
          TextField(L.t("network_selector.search"), text: $search)
            .focused($searchFocused)
            .onChange(of: searchFocused) { _, focused in if focused { isSearching = true } }
            .textInputAutocapitalization(.never)
            .padding(12).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
            .padding(.bottom, 18)
        }
      }
      .frame(height: min(panelHeight - 66, (listContentHeight > 0 ? listContentHeight : panelHeight - 66) + (expanded && !editing ? 60 : 0)))
    }
    .padding(.horizontal, 18)
    .networkSelectorPanel(height: panelHeight, colorScheme: colorScheme)
    .overlay(alignment: .bottom) {
      if canEdit && showBanner && !editing && !isSearching && bannerVisible {
        customizeBanner
          .padding(.horizontal, 8)
          .offset(y: -(panelHeight + 14))
          .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
      }
    }
    .task { await load() }
    .task {
      // RN NetworkSelector.tsx:194 delays the banner entrance by 600ms.
      do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
      withAnimation(.easeOut(duration: 0.3)) { bannerVisible = true }
    }
    .onDisappear { save() }
    }
  }

  private var allNetworksButton: some View {
    Button { choose(nil) } label: {
      RText(L.t("network_selector.all_networks"), .body17, weight: .bold, align: .center)
        .frame(maxWidth: .infinity).frame(height: 48)
        .overlay(alignment: .leading) {
          HStack(spacing: -9) {
            ForEach([8453, 1, 10, 42161], id: \.self) { id in
              AsyncImage(url: networks.first(where: { $0.id == id })?.icons?.badgeURL.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFit()
              } placeholder: { Circle().fill(RColor.fill) }
              .frame(width: 16, height: 16).clipShape(Circle())
              .overlay(Circle().stroke((selected == nil ? (colorScheme == .dark ? RColor.Wallet.networkSelectedDark : RColor.Wallet.networkSelectedLight) : (colorScheme == .dark ? RColor.Wallet.p3White : RColor.Wallet.networkUnselectedLight)), lineWidth: 2))
            }
          }.padding(.leading, 12)
        }
        .background(selected == nil ? selectedBackground(RColor.blue) : chipBackground, in: Capsule())
        .overlay(Capsule().stroke(selected == nil ? RColor.blue.opacity(0.16) : RColor.separatorSecondary, lineWidth: 4.0 / 3.0))
    }.buttonStyle(.pressAnimation(scaleTo: 0.96)).disabled(readOnly)
  }

  private func preferredSelector(_ available: [BackendNetwork]) -> some View {
    let supported = available.filter { !$0.isInternal }
    let favorites = pinned.compactMap { id in supported.first { $0.id == id } }
    let remainder = supported.filter { !pinned.contains($0.id) }
      .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    let ordered = favorites + remainder
    let height = UIScreen.main.bounds.height
    let topInset = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    // NetworkSelector.tsx:626-630 fills every available pinned grid slot.
    let rows = max(1, Int((height * 0.875 - topInset - 66 - 76 - 68) / 60))
    let visibleCount = min(ordered.count, rows * 2)
    let visible = Array(ordered.prefix(expanded ? ordered.count : visibleCount))
    let query = search.lowercased()
    let results = query.isEmpty
      ? favorites + supported.filter { !pinned.contains($0.id) }
      : rankedResults(in: supported, query: query)
    return VStack(spacing: 0) {
      RText(L.t("expanded_state.swap_details_v2.preferred_network"), .title20, weight: .heavy)
        .frame(maxWidth: .infinity).frame(height: 66)
        .overlay(alignment: .bottom) { RColor.separatorTertiary.frame(height: 1) }
        .overlay(alignment: .trailing) {
          if isSearching {
            Button(L.t("button.cancel")) {
              isSearching = false
              searchFocused = false
              search = ""
            }
            .font(.custom(RainbowWeight.bold.rawValue, size: 17)).foregroundStyle(RColor.blue)
            .shadow(color: RColor.blue.opacity(0.4), radius: 12)
            .padding(.horizontal, 10).frame(height: 28)
            .overlay(Capsule().stroke(RColor.blue.opacity(0.08), lineWidth: 4.0 / 3.0))
            .buttonStyle(.pressAnimation())
          }
        }
      ScrollView {
        VStack(spacing: 0) {
          if isSearching {
            grid(results)
          } else {
          Button { choose(nil) } label: {
            RText(L.t("expanded_state.swap_details_v2.automatic"), .body17, weight: .bold)
              .frame(maxWidth: .infinity).frame(height: 48)
              .overlay(alignment: .leading) {
                RText("􀒙", RainbowType(size: 23, lineHeight: 28, tracking: 0, weight: .bold), token: .labelSecondary)
                  .padding(.leading, 20)
              }
              .background(selected == nil ? RColor.fill : RColor.fill.opacity(0.1), in: Capsule())
              .overlay(Capsule().stroke(RColor.labelSecondary.opacity(selected == nil ? 0.16 : 0.02), lineWidth: 4.0 / 3.0))
          }.buttonStyle(.pressAnimation(scaleTo: 0.94)).disabled(readOnly)
          .padding(.top, 14).padding(.bottom, 28)
          grid(visible)
          if ordered.count > visibleCount {
            Button {
              UISelectionFeedbackGenerator().selectionChanged()
              withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { expanded.toggle() }
            } label: {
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
        }
        .padding(.bottom, 18)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listContentHeight = $0 }
      }
      .scrollIndicators(.hidden)
      .scrollDismissesKeyboard(.interactively)
      .safeAreaInset(edge: .bottom) {
        if expanded {
          TextField(L.t("network_selector.search"), text: $search)
            .focused($searchFocused)
            .onChange(of: searchFocused) { _, focused in if focused { isSearching = true } }
            .textInputAutocapitalization(.never)
            .padding(12).background(RColor.fill, in: RoundedRectangle(cornerRadius: 16))
            .padding(.bottom, 18)
        }
      }
      .frame(height: min(panelHeight - 66, (listContentHeight > 0 ? listContentHeight : panelHeight - 66) + (expanded ? 60 : 0)))
    }
    .padding(.horizontal, 18)
    .frame(maxHeight: height * 0.875 - topInset)
    .background(colorScheme == .dark ? RColor.browserCardNoImage : RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(RColor.separatorSecondary, lineWidth: 4.0 / 3.0))
    .overlay(alignment: .top) {
      Capsule().fill(RColor.secondary60.opacity(0.4)).frame(width: 36, height: 5).padding(.top, 6)
    }
    .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
  }


  private func grid(_ items: [BackendNetwork], showMoreChip: Bool = false, moreCount: Int? = nil) -> some View {
    LazyVGrid(columns: columns, spacing: 12) {
      ForEach(items, id: \.id) { network in
        Button {
          if !editing && !readOnly { choose(network.id) }
        } label: {
          HStack(spacing: 0) {
            if network.hasBackendMetadata {
              // ChainImage.tsx:63-69,103-119 scales badge art inside the 24pt slot.
              AsyncImage(url: network.icons?.badgeURL.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFit().frame(width: 38.4, height: 38.4).offset(x: -7.2, y: -4.8)
              } placeholder: { Color.clear }
              .frame(width: 24, height: 24, alignment: .topLeading)
              .clipShape(Circle())
              RText(network.label, .body17, weight: .bold, numberOfLines: 1, align: .center)
                .frame(maxWidth: .infinity)
            } else {
              // NetworkOption.tsx:398-410 gets labels and badges only from backend metadata.
              Spacer(minLength: 0)
            }
          }
          .padding(.horizontal, 12).frame(height: 48)
          .foregroundStyle(RColor.label)
          .background(selected == network.id ? selectedBackground(networkColor(network)) : chipBackground, in: Capsule())
          .overlay(Capsule().stroke(selected == network.id ? networkColor(network).opacity(0.16) : RColor.separatorSecondary.opacity(colorScheme == .dark ? 0.02 : 1), lineWidth: 4.0 / 3.0))
        }
        .disabled(readOnly)
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
        .modifier(NetworkSelectionPulse(isSelected: selected == network.id))
        .onDrag {
          guard editing, !(pinned.count == 1 && pinned.contains(network.id)) else { return NSItemProvider() }
          UIImpactFeedbackGenerator(style: .soft).impactOccurred()
          dragging = network.id
          return NSItemProvider(object: String(network.id) as NSString)
        }
        .onDrop(of: [.plainText], delegate: NetworkDropDelegate(target: network.id, pinnedSection: pinned.contains(network.id), pinned: $pinned, dragging: $dragging))
      }
      if showMoreChip { moreButton(asChip: true, count: moreCount) }
    }
  }
  private func moreButton(asChip: Bool, count: Int? = nil) -> some View {
    Button {
      UISelectionFeedbackGenerator().selectionChanged()
      withAnimation { expanded.toggle() }
    } label: {
      HStack(spacing: 8) {
        if !expanded {
          RText("\(count ?? unpinnedNetworks.count)", .sub15, weight: .bold, token: .labelQuaternary)
            .frame(minWidth: 24).frame(height: 24).background(RColor.fill.opacity(0.1), in: Capsule())
        }
        RText(L.t(asChip ? "network_selector.more" : expanded ? "network_selector.show_less" : "network_selector.show_more"), .body17, weight: .bold, token: .labelQuaternary)
        RText(expanded ? "􀆇" : "􀆈", .caption13, weight: .heavy, token: .labelQuaternary).frame(width: 16)
      }
      .frame(maxWidth: .infinity).frame(height: asChip ? 48 : 68)
      .background(asChip ? chipBackground : .clear, in: Capsule())
    }.buttonStyle(.pressAnimation(scaleTo: 0.925))
  }

  private var customizeBanner: some View {
    HStack(spacing: 12) {
      RText("􀍱", RainbowType(size: 17, lineHeight: 22, tracking: 0, weight: .heavy), color: RColor.FeatureHint.accent)
        .frame(width: 36, height: 36)
        .background(RColor.FeatureHint.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
      VStack(alignment: .leading, spacing: 10) {
        RText(L.t("network_selector.customize_networks_banner.title"), .sub15, weight: .heavy, token: .secondary80)
        (Text(L.t("network_selector.customize_networks_banner.tap_the") + " ")
         + Text(L.t("network_selector.edit")).foregroundColor(RColor.FeatureHint.accent)
         + Text(" " + L.t("network_selector.customize_networks_banner.button_to_set_up")))
          .font(.custom(RainbowWeight.semibold.rawValue, size: 13))
          .foregroundStyle(RColor.labelTertiary)
      }
      Spacer(minLength: 0)
      Button { withAnimation(.easeOut(duration: 0.2)) { dismissBanner() } } label: {
        RText("􀆄", .caption13, weight: .heavy, token: .labelQuaternary).frame(width: 44, height: 44)
      }
    }
    .padding(.horizontal, 16).frame(height: 68)
    .background {
      ZStack(alignment: .bottomTrailing) {
        RoundedRectangle(cornerRadius: 24).fill(.ultraThinMaterial)
        RoundedRectangle(cornerRadius: 3).fill(.ultraThinMaterial)
          .frame(width: 16, height: 16).rotationEffect(.degrees(45))
          .padding(.trailing, 27).offset(y: 4)
      }
    }
    .environment(\.colorScheme, .light)
    .frame(height: 75, alignment: .top)
  }

  private func choose(_ id: Int?) {
    UISelectionFeedbackGenerator().selectionChanged()
    selected = id
    onSelect(id)
  }
  private func save() { Preference<[Int]>.networkSelectorPinned.set(pinned) }
  private func dismissBanner() {
    bannerDismissedAt = Date().timeIntervalSince1970
    Preference<Double>.customizeNetworksBannerDismissedAt.set(bannerDismissedAt)
  }
  private func load() async {
    do { _ = try await BackendNetworksClient().fetchNetworks(); error = false }
    catch { self.error = true }
  }
}

private struct NetworkSelectionPulse: ViewModifier {
  let isSelected: Bool
  @State private var scale: CGFloat = 1
  @State private var pulseGeneration = 0

  func body(content: Content) -> some View {
    content
      .scaleEffect(scale)
      .onChange(of: isSelected) { _, selected in
        pulseGeneration &+= 1
        let generation = pulseGeneration
        guard selected else {
          scale = 1
          return
        }
        // NetworkSelector.tsx:257-265; animationConfigs.ts:13-14,63.
        withAnimation(.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.11)) {
          scale = 0.93
        } completion: {
          guard generation == pulseGeneration else { return }
          withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.2)) { scale = 1 }
        }
      }
  }
}

private struct NetworkSelectorPanel: ViewModifier {
  let height: CGFloat
  let colorScheme: ColorScheme
  @Environment(\.panModalBottomInset) private var bottomInset

  func body(content: Content) -> some View {
    content
      .frame(maxHeight: height)
      .background(colorScheme == .dark ? RColor.browserCardNoImage : RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 42, style: .continuous).stroke(colorScheme == .dark ? RColor.separatorSecondary : Color.white, lineWidth: 4.0 / 3.0))
      .overlay(alignment: .top) {
        Capsule().fill(RColor.secondary60.opacity(0.4)).frame(width: 36, height: 5).padding(.top, 6)
      }
      .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
      .padding(.horizontal, 8).padding(.bottom, max(bottomInset + 5, 8))
      .frame(maxHeight: .infinity, alignment: .bottom)
  }
}

private extension View {
  func networkSelectorPanel(height: CGFloat, colorScheme: ColorScheme) -> some View {
    modifier(NetworkSelectorPanel(height: height, colorScheme: colorScheme))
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
        guard old != destination else { return }
        UISelectionFeedbackGenerator().selectionChanged()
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
