// Port of src/__swaps__/screens/Swap/components/TokenList/TokenToBuyList.tsx
// Token list: network selector; 40pt section headers (top 20, bottom 10, horizontal 20)
// └── 56pt CoinRow: horizontal 20, icon 36, gap 10, name 17, subtitle 13
//     ├── sell: balance and native balance pill
//     └── buy: info and favorite actions, 12pt leading gap
// └── ListEmpty: centered ghost 26, gap 16, title 20, liquidity description 14; horizontal 44.
import SwiftUI
import Observation
import UIKit

struct SwapTokenList: View {
  enum Side { case sell, buy }
  let side: Side
  let inputAsset: WalletAsset?
  var selectedColor: Color = RColor.label
  var onFocusChange: (Bool) -> Void = { _ in }
  let onCancel: () -> Void
  let onSelect: (WalletAsset) -> Void

  @AppStorage("swaps.preferredNetwork") private var preferredNetwork = 0
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme
  @State private var store = DiscoverStore()
  @State private var positions = PositionsStore()
  @State private var completedQuery = ""
  @State private var lastAnsweredTokens: [DiscoverToken]?
  @State private var lastAnsweredChain: Int?
  @State private var failedQuery: String?
  @State private var failedChain: Int?
  private let verifiedCache = SwapVerifiedTokens.shared
  @State private var favoritesLoaded = false
  @State private var query = ""
  @State private var inputMetadata: DiscoverToken?
  private let recents = RecentSwapsStore.shared
  @State private var showingNetworks = false
  @FocusState private var focused: Bool

  private func matches(_ name: String, _ symbol: String, _ address: String) -> Bool {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return term.isEmpty || name.localizedCaseInsensitiveContains(term) || symbol.localizedCaseInsensitiveContains(term) || address.lowercased() == term.lowercased()
  }

  private var bridgeColor: Color {
    let token: RForeground
    switch store.selectedChain ?? 1 {
    case 42161: token = .arbitrum
    case 10: token = .optimism
    case 137: token = .polygon
    case 8453: token = .base
    case 7777777: token = .zora
    case 56: token = .bsc
    case 43114: token = .avalanche
    case 81457: token = .blast
    case 666666666: token = .degen
    default: token = .mainnet
    }
    return token.resolve(mode: colorScheme == .dark ? .dark : .light)
  }

  private var accountIconColor: Color {
    let color = app.accentColor
    let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
    guard UIColor(color).resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return color }
    func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGFloat {
      0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
    let background = colorScheme == .dark ? luminance(25 / 255, 26 / 255, 28 / 255) : 1
    let foreground = luminance(r, g, b)
    let contrast = (max(background, foreground) + 0.05) / (min(background, foreground) + 0.05)
    guard contrast < (colorScheme == .dark ? 2.125 : 1.5) else { return color }
    func adjust(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, lightness: CGFloat, saturation: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
      let red = linear(red), green = linear(green), blue = linear(blue)
      func lab(_ c: CGFloat) -> CGFloat { c > 0.008856452 ? pow(c, 1 / 3) : c / 0.12841855 + 16 / 116 }
      let x = lab((red * 0.4124564 + green * 0.3575761 + blue * 0.1804375) / 0.95047)
      let y = lab(red * 0.2126729 + green * 0.7151522 + blue * 0.0721750)
      let z = lab((red * 0.0193339 + green * 0.1191920 + blue * 0.9503041) / 1.08883)
      let a = 500 * (x - y), b = 200 * (y - z)
      let chroma = hypot(a, b)
      let factor = chroma > 0 ? (chroma + saturation * 18) / chroma : 1
      let fy = (116 * y - 16 + lightness * 18 + 16) / 116
      func xyz(_ c: CGFloat) -> CGFloat { c * c * c > 0.008856452 ? c * c * c : 0.12841855 * (c - 16 / 116) }
      let nx = 0.95047 * xyz(fy + a * factor / 500), ny = xyz(fy), nz = 1.08883 * xyz(fy - b * factor / 200)
      func srgb(_ c: CGFloat) -> CGFloat {
        let value = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
        return min(max(value, 0), 1)
      }
      return (srgb(3.2404542 * nx - 1.5371385 * ny - 0.4985314 * nz),
              srgb(-0.9692660 * nx + 1.8760108 * ny + 0.0415560 * nz),
              srgb(0.0556434 * nx - 0.2040259 * ny + 1.0572252 * nz))
    }
    let shifted = adjust(r, g, b, lightness: colorScheme == .dark ? 1 : -0.5, saturation: 0)
    let saturated = adjust(shifted.0, shifted.1, shifted.2, lightness: 0, saturation: 0.5)
    return Color(red: Double(saturated.0), green: Double(saturated.1), blue: Double(saturated.2))
  }

  private func bridgeMatches(_ token: DiscoverToken) -> Bool {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return term.isEmpty || token.name.lowercased().hasPrefix(term) || token.symbol.lowercased().hasPrefix(term) ||
      (AddressValidation.looksLikeAddress(term) && token.address.lowercased() == term)
  }

  private var allowedNetworks: [Int] {
    guard let assets = app.userAssets else { return [] }
    let poolAddresses = Set((positions.positions?.positions ?? []).flatMap {
      ($0.deposits + $0.pools + $0.stakes + $0.borrows + $0.rewards).compactMap { $0.poolAddress?.lowercased() }
    })
    var balances: [Int: Decimal] = [:]
    var order: [Int] = []
    for asset in assets.sorted(by: { $0.nativeValue > $1.nativeValue }) where !poolAddresses.contains(asset.address.lowercased()) {
      if balances[asset.chainId] == nil { order.append(asset.chainId) }
      balances[asset.chainId, default: 0] += asset.nativeValue
    }
    for network in BackendNetworksStore.shared.networks where !network.isInternal && balances[network.id] == nil {
      order.append(network.id)
      balances[network.id] = 0
    }
    return order.enumerated().filter { side == .buy || balances[$0.element] != 0 }.sorted {
      let lhs = balances[$0.element] ?? 0
      let rhs = balances[$1.element] ?? 0
      return lhs == rhs ? $0.offset < $1.offset : lhs > rhs
    }.map(\.element)
  }

  private var held: [WalletAsset] {
    (app.userAssets ?? []).filter {
      (store.selectedChain == nil || $0.chainId == store.selectedChain) && matches($0.name, $0.symbol, $0.address)
    }
  }
  private var favorites: [DiscoverToken] {
    let saved = store.favoritesStore.orderedTokens
    let pendingIDs = store.favoritesStore.pendingFavoriteIDs
    let candidates = saved + (verifiedCache.tokens[store.selectedChain ?? 1] ?? []) + (app.userAssets ?? []).map(DiscoverToken.init)
    let pending = pendingIDs.compactMap { id in
      candidates.first {
        $0.id == id || ($0.networks?["1"]).map { "1:\($0.address.lowercased())" } == id
      }
    }
    let remaining = saved.filter { !pendingIDs.contains($0.id) }
    return (pending + remaining).compactMap { token in
      guard let chain = store.selectedChain else { return token }
      return token.chainId == chain ? token : token.onNetwork(chain)
    }.filter {
      matches($0.name, $0.symbol, $0.address)
    }
  }
  private var bridge: DiscoverToken? {
    guard let inputAsset, let chain = store.selectedChain, inputAsset.chainId != chain,
          let metadata = inputMetadata, let token = metadata.onNetwork(chain),
          metadata.bridging?.networks?[String(chain)]?.bridgeable == true,
          bridgeMatches(token) else { return nil }
    return token
  }
  private var recent: [DiscoverToken] {
    let items = store.selectedChain.map { recents.byChain[$0] ?? [] } ?? recents.byChain.values.flatMap { $0 }
    return items.filter { $0.id != bridge?.id && matches($0.name, $0.symbol, $0.address) }
  }
  private var results: [DiscoverToken] {
    let searched = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let chain = store.selectedChain ?? 1
    let failed = failedQuery == searched && failedChain == chain
    let tokens: [DiscoverToken]
    if searched.isEmpty {
      tokens = verifiedCache.tokens[chain] ?? []
    } else if failed && lastAnsweredChain != chain {
      tokens = []
    } else {
      tokens = lastAnsweredTokens ?? (failed ? [] : verifiedCache.tokens[chain] ?? [])
    }
    return tokens.compactMap { token in
      let selected = store.selectedChain.flatMap { token.chainId == $0 ? token : token.onNetwork($0) } ?? token
      guard (store.selectedChain == nil || selected.chainId == store.selectedChain),
        selected.id != bridge?.id && !recent.contains(where: { $0.id == selected.id }) && !favorites.contains(where: { $0.id == selected.id }) else { return nil }
      return selected
    }
  }

  private var otherNetworks: [DiscoverToken] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      .replacingOccurrences(of: "^\\$", with: "", options: .regularExpression)
    guard term.count > 1, completedQuery.lowercased() == query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
      bridge == nil, recent.isEmpty, favorites.isEmpty, !results.contains(where: { $0.isVerified || $0.isNativeAsset }),
      let chain = store.selectedChain,
      !(failedQuery == query.trimmingCharacters(in: .whitespacesAndNewlines) && failedChain == chain && lastAnsweredChain != chain) else { return [] }
    return (lastAnsweredTokens ?? []).filter { token in
      token.isVerified && token.chainId != chain && token.networks?[String(chain)] == nil &&
        (token.name.lowercased() == term || token.symbol.lowercased() == term ||
          token.address.lowercased() == term || token.networks?.values.contains(where: { $0.address.lowercased() == term }) == true)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        RText("􀊫", RainbowType(size: 17, lineHeight: 17, tracking: 0, weight: .bold), token: .labelQuaternary)
          .frame(width: 36, height: 36)
          .overlay(Circle().stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(colorScheme == .dark ? 0.03 : 0.0003), lineWidth: 4.0 / 3.0))
        TextField("", text: $query, prompt: Text(side == .buy ? L.t("swap.find_a_token_to_buy") : L.t("swap.search_your_tokens"))
          .foregroundColor(colorScheme == .dark ? Color(hex: 0xF5F8FF).opacity(0.3) : RColor.labelQuaternary))
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
          .focused($focused).textInputAutocapitalization(.never).autocorrectionDisabled()
        if focused {
          Button(L.t("button.cancel")) { query = ""; focused = false }
            .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(selectedColor)
            .padding(.horizontal, 12 - 4.0 / 3.0).frame(height: 36)
            .background(selectedColor.opacity(colorScheme == .dark ? 0.1 : 0.08), in: Capsule())
            .overlay(Capsule().stroke(selectedColor.opacity(colorScheme == .dark ? 0.06 : 0.01), lineWidth: 4.0 / 3.0))
            .buttonStyle(.pressAnimation(scaleTo: 0.8))
        } else if side == .buy && query.isEmpty {
          Button(L.t("button.paste")) { query = UIPasteboard.general.string ?? "" }
            .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(Color.blue50)
            .padding(.horizontal, 12 - 4.0 / 3.0).frame(height: 36)
            .overlay(Capsule().stroke(Color.blue50.opacity(colorScheme == .dark ? 0.08 : 0.06), lineWidth: 4.0 / 3.0))
            .buttonStyle(.pressAnimation(scaleTo: 0.8))
        } else if !query.isEmpty {
          Button(L.t("button.cancel")) { query = ""; focused = false }
            .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(selectedColor)
            .padding(.horizontal, 12 - 4.0 / 3.0).frame(height: 36)
            .background(selectedColor.opacity(colorScheme == .dark ? 0.1 : 0.08), in: Capsule())
            .overlay(Capsule().stroke(selectedColor.opacity(colorScheme == .dark ? 0.06 : 0.01), lineWidth: 4.0 / 3.0))
            .buttonStyle(.pressAnimation(scaleTo: 0.8))
        } else {
          Button(L.t("button.done"), action: onCancel).foregroundStyle(RColor.label)
        }
      }
      .padding(.horizontal, 20).frame(height: 76)
      HStack(spacing: 6) {
        RText(side == .buy ? "􀆪" : "􀣽", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: side == .buy ? .heavy : .black),
              color: side == .buy ? RColor.labelSecondary : accountIconColor)
          .shadow(color: side == .sell && colorScheme == .dark ? accountIconColor.opacity(0.2) : .clear, radius: 10)
          .frame(width: 16)
        RText(L.t(side == .buy ? "exchange.filter_by_network" : "exchange.my_tokens"), .sub15, weight: .heavy,
              color: side == .buy ? RColor.labelSecondary : RColor.label)
        Spacer()
        Button { showingNetworks = true } label: {
          HStack(spacing: 6) {
            if let icon = store.selectedChain.flatMap({ store.networks[$0]?.icons?.badgeURL }).flatMap(URL.init(string:)) {
              AsyncImage(url: icon) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
                .frame(width: 25.6, height: 25.6).offset(y: 1.6)
                .frame(width: 16, height: 16).clipShape(Circle())
            }
            RText(store.selectedChain.flatMap { store.networks[$0]?.label } ?? L.t("exchange.all_networks"), .sub15, weight: .heavy,
                  color: colorScheme == .dark ? RColor.labelSecondary : RColor.label)
            RText("􀆏", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .bold),
                  color: colorScheme == .dark ? RColor.labelTertiary : RColor.labelSecondary)
          }
        }.buttonStyle(.pressAnimation())
        .accessibilityIdentifier("chain-selection-\(side == .buy ? "output" : "input")")
      }.padding(.horizontal, 20).frame(height: 48)
      GeometryReader { geometry in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if side == .sell {
            ForEach(held) { asset in sellRow(asset) }
          } else {
            if let bridge {
              section(L.t("token_search.section_header.bridge"), symbol: "􀊝", color: bridgeColor, tokens: [bridge])
                .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.1), value: store.selectedChain)
            }
            section(L.t("token_search.section_header.recent"), symbol: "􀐫", color: Color(hex: 0x268FFF), tokens: recent)
            section(L.t("token_search.section_header.favorites"), symbol: "􀋃", color: Color(hex: 0xFFDA24), tokens: favorites.filter { token in token.id != bridge?.id && !recent.contains { $0.id == token.id } })
            section(L.t("token_search.section_header.verified"), symbol: "􀇻", color: Color(hex: 0x268FFF), tokens: results.filter { $0.isVerified || $0.isNativeAsset })
            section(L.t("token_search.section_header.on_other_networks"), symbol: "􀊫", color: Color.blue50, tokens: otherNetworks, hideFavorites: true)
            section(L.t("token_search.section_header.unverified"), symbol: "􀇿", color: Color(hex: 0xFFDA24), tokens: results.filter { !$0.isVerified && !$0.isNativeAsset })
          }
          if !store.isLoading && (side == .sell ? held.isEmpty : favoritesLoaded && !verifiedCache.loading.contains(store.selectedChain ?? 1) && bridge == nil && recent.isEmpty && favorites.isEmpty && results.isEmpty && otherNetworks.isEmpty) {
            VStack(spacing: 16) {
              Text("👻").font(.system(size: 26))
              RText(L.t("token_search.nothing_found"), .title20, weight: .semibold, token: .labelTertiary, align: .center)
              RText(
                L.t(side == .buy && store.selectedChain.map { $0 != 1 && !(store.networks[$0]?.testnet ?? false) } == true
                    ? "swap.tokens_input.nothing_found_description_l2" : "swap.tokens_input.nothing_found_description",
                    ["action": L.t("button.swap").lowercased()]),
                .deprecated14, weight: .regular, token: .labelQuaternary, align: .center
              )
            }
            .padding(.horizontal, 44).frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height - 28))
          }
        }.padding(.bottom, 28)
      }.scrollIndicators(.visible).scrollDismissesKeyboard(.interactively)
      }
    }
    .background(Color.clear)
    .onChange(of: focused) { _, value in onFocusChange(value) }
    .onChange(of: query) { _, value in
      if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        lastAnsweredTokens = nil
        lastAnsweredChain = nil
        completedQuery = ""
        failedQuery = nil
        failedChain = nil
      }
    }
    .sheet(isPresented: $showingNetworks) {
      NetworkSelector(selected: $store.selectedChain, onSelect: { _ in showingNetworks = false },
                      allowedNetworks: allowedNetworks, fillPinnedSection: false,
                      canEdit: false, canSelectAllNetworks: side == .sell)
        .presentationBackground(.clear)
    }
    .task(id: app.account?.address) {
      guard let address = app.account?.address else { return }
      await positions.load(address: address, currency: NativeCurrency.selected.code,
                           chainIds: BackendNetworksStore.shared.networks.map(\.id))
    }
    .task {
      async let networks: Void = store.loadNetworks()
      await store.favoritesStore.loadDefaults()
      favoritesLoaded = true
      _ = await networks
    }
    .task(id: "\(query)|\(store.selectedChain ?? 1)") {
      guard side == .buy else { return }
      let searched = query.trimmingCharacters(in: .whitespacesAndNewlines)
      let chain = store.selectedChain ?? 1
      if searched.isEmpty {
        await verifiedCache.refresh(chainId: chain)
      } else {
        failedQuery = nil
        failedChain = nil
        await store.search(searched)
        guard !Task.isCancelled else { return }
        if store.error == nil {
          lastAnsweredTokens = store.tokens
          lastAnsweredChain = chain
          completedQuery = searched
          failedQuery = nil
          failedChain = nil
        } else {
          failedQuery = searched
          failedChain = chain
        }
      }
    }
    .task(id: inputAsset?.id) {
      if side == .buy { store.selectedChain = inputAsset?.chainId ?? (preferredNetwork == 0 ? 1 : preferredNetwork) }
      await loadInputMetadata()
    }
  }


  private func loadInputMetadata() async {
    inputMetadata = nil
    guard side == .buy, let inputAsset else { return }
    var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens/")
    components?.queryItems = [URLQueryItem(name: "query", value: inputAsset.address)]
    guard let url = components?.url else { return }
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    struct Response: Decodable { let data: [DiscoverToken] }
    guard let response: Response = try? await decodeSuccessfulResponse(request), !Task.isCancelled else { return }
    inputMetadata = response.data.first {
      $0.chainId == inputAsset.chainId && $0.address.lowercased() == inputAsset.address.lowercased()
    }
  }

  private func sellRow(_ asset: WalletAsset) -> some View {
    Button { onSelect(asset) } label: {
      HStack(spacing: 10) {
        RainbowCoinIcon(icon: asset.iconURL, symbol: asset.symbol, size: 36, chainBadge: asset.chainId == 1 ? nil : asset.chainBadgeURL)
        VStack(alignment: .leading, spacing: 10) {
          RText(asset.name, .body17Semibold, numberOfLines: 1)
          RText(asset.balanceDisplay, .caption13Semibold, token: .labelTertiary, numberOfLines: 1)
        }
        Spacer(minLength: 0)
        RText(asset.nativeDisplay, .caption13Semibold, token: .labelSecondary)
          .padding(.horizontal, 10).padding(.vertical, 7).background(RColor.fillSecondary, in: Capsule())
      }.padding(.horizontal, 20).frame(height: 56).contentShape(Rectangle())
    }.buttonStyle(.pressAnimation(scaleTo: 0.95))
  }

  @ViewBuilder private func section(_ title: String, symbol: String, color: Color, tokens: [DiscoverToken], hideFavorites: Bool = false) -> some View {
    if !tokens.isEmpty {
      HStack(spacing: 6) {
        RText(symbol, RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .heavy), color: color).frame(width: 16, height: 8)
        RText(title, .sub15, weight: .heavy)
      }.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 10).frame(height: 40)
      ForEach(tokens) { token in buyRow(token, hideFavorite: hideFavorites) }
    }
  }

  private func buyRow(_ token: DiscoverToken, hideFavorite: Bool = false) -> some View {
    let favorite = store.favoritesStore.contains(token)
    return
    HStack(spacing: 10) {
      Button {
        focused = false
        let held = app.userAssets?.first { $0.chainId == token.chainId && $0.address.lowercased() == token.address.lowercased() }
        var selected = held ?? token.walletAsset(networks: store.networks)
        if selected.type == nil { selected.type = token.type }
        onSelect(selected)
      } label: {
        HStack(spacing: 10) {
          RainbowCoinIcon(icon: token.iconURL.flatMap(URL.init(string:)), symbol: token.symbol, size: 36,
            chainBadge: token.chainId == 1 ? nil : store.networks[token.chainId]?.icons?.badgeURL.flatMap(URL.init(string:)))
          VStack(alignment: .leading, spacing: 10) {
            RText(token.name, .body17Semibold, numberOfLines: 1)
            RText(token.symbol, .caption13Semibold, token: .labelTertiary, numberOfLines: 1)
          }
          Spacer(minLength: 0)
        }.frame(minWidth: 0, maxWidth: .infinity).contentShape(Rectangle())
      }.buttonStyle(.pressAnimation(scaleTo: 0.95))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(token.name), \(token.symbol)")
      .accessibilityIdentifier("token-to-buy-\(token.name.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: "-"))-\(token.chainId)")
      NativeContextMenu(
        title: "\(L.t(token.isVerified || token.isNativeAsset ? "token_search.section_header.verified" : "token_search.section_header.unverified")) \(L.t("exchange.coin_row.token"))",
        primaryAction: true,
        actions: {
          var actions: [UIMenuElement] = [
            UIAction(title: L.t("exchange.coin_row.copy_contract_address"), image: UIImage(systemName: "doc.on.doc")) { _ in
              UIPasteboard.general.string = token.address
            }
          ]
          if let base = store.networks[token.chainId]?.defaultExplorer?.url,
             let url = URL(string: base.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/address/" + token.address) {
            actions.append(UIAction(title: L.t("exchange.coin_row.view_on", ["blockExplorerName": store.networks[token.chainId]?.defaultExplorer?.label ?? "Explorer"]), image: UIImage(systemName: "link")) { _ in
              UIApplication.shared.open(url)
            })
          }
          return actions
        }
      ) {
        RText("􀅳", RainbowType(size: 14, lineHeight: 14, tracking: 0, weight: .heavy), token: .labelQuaternary)
          .opacity(colorScheme == .dark ? 1 : 0.75)
          .frame(width: 28, height: 28)
          .overlay(Circle().stroke(Color(hex: colorScheme == .dark ? 0xF5F8FF : 0x09111F).opacity(0.03), lineWidth: 4.0 / 3.0))
          .frame(height: 44)
      }
      .fixedSize(horizontal: true, vertical: false)
      .layoutPriority(1)
      if !hideFavorite {
      Button { store.toggleFavorite(token) } label: {
        RText("􀋃", RainbowType(size: 12, lineHeight: 12, tracking: 0, weight: .black),
              color: favorite ? Color(hex: 0xFFCB0F) : RColor.labelQuaternary)
          .opacity(colorScheme == .dark ? 1 : 0.75)
          .frame(width: 28, height: 28)
          .background {
            if favorite {
              Circle().fill(Color(hex: 0xFFCB0F).opacity(colorScheme == .dark ? 0.16 : 0.25))
            } else if colorScheme == .dark {
              Circle().rainbowForeground(.fillQuaternary)
            } else {
              Circle().fill(Color(hex: 0x09111F).opacity(0.04))
            }
          }
          .overlay(Circle().stroke(favorite ? Color(hex: 0xFFCB0F).opacity(0.1) : RColor.separatorTertiary, lineWidth: 4.0 / 3.0))
          .frame(height: 44)
      }.buttonStyle(.pressAnimation())
      .fixedSize(horizontal: true, vertical: false)
      .layoutPriority(1)
        .accessibilityLabel(favorite ? "Remove from Favorites" : "Add to Favorites")
      }
    }.padding(.horizontal, 20).frame(height: 56)
  }
}

// searchV2.ts:98–116, 355–371, 398–408, 598–653.
@MainActor @Observable final class SwapVerifiedTokens {
  static let shared = SwapVerifiedTokens()
  private static let key = "swapVerifiedTokenSearch"
  private(set) var tokens: [Int: [DiscoverToken]]
  private(set) var loading: Set<Int> = []

  private init() {
    if let data = UserDefaults.standard.data(forKey: Self.key),
       let cached = try? JSONDecoder().decode([Int: [DiscoverToken]].self, from: data) {
      tokens = cached
    } else {
      tokens = [:]
    }
  }

  func refresh(chainId: Int) async {
    guard loading.insert(chainId).inserted else { return }
    defer { loading.remove(chainId) }
    var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens/\(chainId)/")
    components?.queryItems = [URLQueryItem(name: "list", value: "verifiedAssets")]
    guard let url = components?.url else { return }
    var request = URLRequest(url: url)
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    struct Response: Decodable { let data: [DiscoverToken] }
    do {
      let response: Response = try await decodeSuccessfulResponse(request)
      let ranked = response.data.enumerated().compactMap { index, token -> (Int, DiscoverToken)? in
        guard let asset = token.chainId == chainId ? token : token.onNetwork(chainId),
              asset.iconURL?.isEmpty == false else { return nil }
        return (index, asset)
      }.sorted {
        if $0.1.isNativeAsset != $1.1.isNativeAsset { return $0.1.isNativeAsset }
        if $0.1.highLiquidity != $1.1.highLiquidity { return $0.1.highLiquidity }
        let left = $0.1.networks?.count ?? 0, right = $1.1.networks?.count ?? 0
        return left == right ? $0.0 < $1.0 : left > right
      }
      guard !Task.isCancelled else { return }
      tokens[chainId] = ranked.prefix(24).map { $0.1 }
      if let data = try? JSONEncoder().encode(tokens) { UserDefaults.standard.set(data, forKey: Self.key) }
    } catch {}
  }
}
