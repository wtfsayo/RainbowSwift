// Port of src/features/positions/screens/PositionSheet.tsx
// SimpleSheet: inset 20, bottom 50. Header: vendor icon 48, name 15 heavy,
// total 26 heavy, open-dapp button height 40, radius 20. Separator gap 24.
// Sections: headings 17 heavy, rows with 40pt coin and gap 10, vertical gap 20.
import SwiftUI

struct PositionSheet: View {
  let position: DisplayPosition
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL
  @Environment(AppRouter.self) private var router
  @Environment(\.colorScheme) private var colorScheme
  @State private var selectedAsset: WalletAsset?
  @State private var networks = (try? BackendNetworksClient.bundledNetworks()) ?? []

  private var color: Color {
    let fallback: Color = colorScheme == .dark ? .white : .white10
    guard let value = position.dapp?.colors?.primary, !value.isEmpty else {
      let hex = (position.dapp?.colors?.fallback ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
      return UInt32(hex, radix: 16).map(Color.init(hex:)) ?? fallback
    }
    let hex = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    return UInt32(hex, radix: 16).map(Color.init(hex:)) ?? fallback
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        HStack(spacing: 10) {
          AsyncImage(url: position.dapp?.iconUrl.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
          } placeholder: { color }
          .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 14))
          VStack(alignment: .leading, spacing: 10) {
            RText(position.dappName.replacingOccurrences(of: "-", with: " ").lowercased().prefix(1).uppercased() + position.dappName.replacingOccurrences(of: "-", with: " ").lowercased().dropFirst(), .sub15, weight: .heavy, color: color, numberOfLines: 1)
            RText(position.totals.total.display, .heading26, weight: .heavy, numberOfLines: 1)
          }
          Spacer(minLength: 0)
          if let string = position.dapp?.url, let url = URL(string: string), !string.isEmpty {
            Button { openURL(url) } label: {
              RText(L.t("positions.open_dapp"), .body17, weight: .heavy, color: color)
                .padding(.horizontal, 12).frame(height: 40)
                .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            }.buttonStyle(.pressAnimation())
          }
        }
        Rectangle().fill(RColor.separatorTertiary).frame(height: 1)
        VStack(alignment: .leading, spacing: 20) {
          section(L.t("positions.deposits"), items: position.deposits, showTokenVersion: true)
          section(L.t("positions.pools"), items: position.pools)
          section(L.t("positions.stakes"), items: position.stakes)
          section(L.t("positions.borrows"), items: position.borrows)
          section(L.t("positions.rewards"), items: position.rewards)
        }
      }
      .padding(20)
      .padding(.bottom, 30)
    }
    .rainbowBackgroundMode(.surfaceSecondary)
    .background(RColor.surfaceSecondaryElevated.ignoresSafeArea())
    .expandedAssetSheet(item: $selectedAsset) { asset in
      ExpandedAssetSheet(asset: asset) { selectedAsset = nil; router.present(.send) }
    }
    .task { if let fetched = try? await BackendNetworksClient().fetchNetworks() { networks = fetched } }
  }

  @ViewBuilder private func section(_ title: String, items: [PositionItem], showTokenVersion: Bool = false) -> some View {
    if !items.isEmpty {
      RText(title, .body17, weight: .heavy)
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        let ordered = Array(item.underlying.prefix(2))
        let native = ordered.first.flatMap { first in networks.first { $0.id == first.asset.chainId.value }?.nativeAsset?.symbol.lowercased() }
        let firstSymbol = ordered.first?.asset.symbol.lowercased()
        let asset = item.isLP && ordered.count == 2 && item.allocation?.count == 2 && native != nil && (firstSymbol == native || firstSymbol == "w" + native!)
          ? ordered[1].asset : (item.underlying.first?.asset ?? item.asset)
        let owned = model.userAssets?.first { $0.chainId == asset.chainId.value && $0.address.lowercased() == asset.address.lowercased() }
        let chain = networks.first { $0.id == asset.chainId.value }
        Button {
          selectedAsset = owned ?? WalletAsset(token: asset.address, chainId: asset.chainId.value, chainName: asset.network,
            symbol: asset.symbol, name: asset.name, decimals: asset.decimals ?? 18,
            iconURL: asset.iconUrl.flatMap(URL.init(string:)), primaryColor: asset.colors?.primary ?? asset.colors?.fallback,
            isNativeAsset: asset.address.lowercased() == chain?.nativeAsset?.address.lowercased(),
            chainBadgeURL: chain?.icons?.badgeURL.flatMap(URL.init(string:)),
            priceUSD: asset.price?.value, relativeChange24h: asset.price?.relativeChange24h, type: asset.type,
            transferable: asset.transferable, creationDate: WalletAsset.parseCreationDate(asset.creationDate))
        } label: { row(item, asset: asset, showTokenVersion: showTokenVersion) }
        .buttonStyle(.pressAnimation())
      }
    }
  }

  @ViewBuilder private func row(_ item: PositionItem, asset: PlatformAsset, showTokenVersion: Bool) -> some View {
    if item.isLP {
      poolRow(item)
    } else {
      tokenRow(item, asset: asset, showVersion: showTokenVersion)
    }
  }

  private func tokenRow(_ item: PositionItem, asset: PlatformAsset, showVersion: Bool) -> some View {
    HStack(spacing: 10) {
      RainbowCoinIcon(
        icon: asset.iconUrl.flatMap(URL.init(string:)), symbol: asset.symbol,
        color: (asset.colors?.primary ?? asset.colors?.fallback).flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }.map(Color.init(hex:)),
        chainBadge: asset.chainId.value == 1 ? nil : networks.first(where: { $0.id == asset.chainId.value })?.icons?.badgeURL.flatMap(URL.init(string:))
      )
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          RText(item.name.map { "\(asset.symbol) for \($0)" } ?? asset.name, .body17, weight: .semibold, numberOfLines: 1)
          if showVersion, let version = item.dappVersion { versionBadge(version) }
          Spacer(minLength: 0)
          RText(item.value.display, .body17, weight: .medium, numberOfLines: 1)
        }
        HStack {
          let quantity = item.underlying.first?.quantity ?? item.quantity
          // convertRawAmountToDecimalFormat(value, decimals = 18): a platform asset may omit decimals.
          RText(AmountFormatting.balanceDisplay(Decimal(string: quantity) ?? 0, decimals: asset.decimals ?? 18, symbol: asset.symbol), .caption13, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
          if let apy = item.apy, let value = Double(apy) {
            RText(value < 0.0001 ? "< 0.01% APY" : String(format: "%.2f%% APY", value * 100), .caption13, weight: .bold, color: color)
              .padding(.horizontal, 5).frame(height: 18).background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
          }
          Spacer(minLength: 0)
          RText(AmountFormatting.percentChange(asset.price?.relativeChange24h ?? 0), .caption13, weight: .medium, color: (asset.price?.relativeChange24h ?? 0) < 0 ? Color(hex: 0x898D97) : RColor.Legacy.green)
        }
      }
    }
    .frame(height: 40)
  }

  private func poolRow(_ item: PositionItem) -> some View {
    let assets = Array(item.underlying.prefix(2))
    let native = assets.first.flatMap { first in networks.first { $0.id == first.asset.chainId.value }?.nativeAsset?.symbol.lowercased() }
    let firstSymbol = assets.first?.asset.symbol.lowercased()
    let displayAssets = assets.count == 2 && item.allocation?.count == 2 && native != nil && (firstSymbol == native || firstSymbol == "w" + native!) ? [assets[1], assets[0]] : assets
    let title = assets.map(\.asset.symbol).joined(separator: " / ")
      + (item.underlying.count > 2 ? " / \(L.t("positions.lp_allocation.other"))" : "")
      + (item.name.map { " for \($0)" } ?? "")
    let range = L.t("positions.lp_range_status.\(item.rangeStatus ?? "full_range")")
    return HStack(spacing: 10) {
      ZStack(alignment: .topLeading) {
        if displayAssets.count >= 2 {
          let over = displayAssets[0].asset
          let under = displayAssets[1].asset
          RainbowCoinIcon(icon: under.iconUrl.flatMap(URL.init(string:)), symbol: under.symbol, size: 30)
          RainbowCoinIcon(icon: over.iconUrl.flatMap(URL.init(string:)), symbol: over.symbol, size: 34)
            .padding(2)
            .background(RColor.surfacePrimary, in: Circle())
            .offset(x: 4, y: 4)
          if over.chainId.value != 1,
             let url = networks.first(where: { $0.id == over.chainId.value })?.icons?.badgeURL.flatMap(URL.init(string:)) {
            PositionChainBadge(url: url).offset(x: -9, y: 20)
          }
        } else if let asset = displayAssets.first?.asset {
          RainbowCoinIcon(
            icon: asset.iconUrl.flatMap(URL.init(string:)), symbol: asset.symbol,
            color: (asset.colors?.primary ?? asset.colors?.fallback).flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }.map(Color.init(hex:)),
            chainBadge: asset.chainId.value == 1 ? nil : networks.first(where: { $0.id == asset.chainId.value })?.icons?.badgeURL.flatMap(URL.init(string:))
          )
        }
      }.frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          RText(title, .body17, weight: .medium, numberOfLines: 1)
          if let version = item.dappVersion { versionBadge(version) }
          Spacer(minLength: 0)
          RText(item.value.display, .body17, weight: .medium, numberOfLines: 1)
        }
        HStack(spacing: 6) {
          Circle().fill(item.rangeStatus == "out_of_range" ? RColor.Legacy.red : RColor.Legacy.green)
            .overlay(Circle().stroke(Color.black.opacity(0.02), lineWidth: 1))
            .shadow(color: (item.rangeStatus == "out_of_range" ? RColor.Legacy.red : RColor.Legacy.green).opacity(0.2), radius: 6, x: 0, y: 2)
            .frame(width: 7, height: 7)
          RText(range, .caption13, weight: .semibold, token: .labelTertiary)
          rangeBadge(item)
          Spacer(minLength: 0)
          if let allocation = item.allocationDisplay {
            RText(allocation, .caption13, weight: .medium, token: .labelSecondary)
          }
        }
      }
    }.frame(height: 40)
  }

  private func rangeBadge(_ item: PositionItem) -> some View {
    let assets = item.underlying.filter { $0.quantity != "0" }
    return HStack(spacing: 2) {
      ForEach(Array(assets.enumerated()), id: \.offset) { index, underlying in
        let percentage = Double(item.allocation?.indices.contains(index) == true ? item.allocation![index] : 0)
        let hex = (underlying.asset.colors?.primary ?? underlying.asset.colors?.fallback ?? "000000").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let badgeColor = UInt32(hex, radix: 16).map(Color.init(hex:)) ?? .black
        let first = index == 0
        let last = index == assets.count - 1
        let fullRadius = percentage == 0 || percentage == 1
        let shape = UnevenRoundedRectangle(topLeadingRadius: first || fullRadius ? 4 : 2,
                                           bottomLeadingRadius: first || fullRadius ? 4 : 2,
                                           bottomTrailingRadius: last || fullRadius ? 4 : 2,
                                           topTrailingRadius: last || fullRadius ? 4 : 2)
        let gradient = !first && !last
          ? [Color.white.opacity(0.1), .clear, Color.white.opacity(0.1)]
          : [Color.clear, Color.white.opacity(0.15), Color.white.opacity(0.3)]
        shape.fill(badgeColor)
          .overlay(shape.fill(LinearGradient(colors: gradient, startPoint: first ? .leading : .trailing, endPoint: first ? .trailing : .leading)))
          .frame(width: percentage == 1 ? 32 : percentage == 0 ? 0 : min(24, max(8, percentage * 32)), height: 10)
          .shadow(color: badgeColor.opacity(0.2), radius: 9, x: 0, y: 3)
      }
    }.frame(width: 32, height: 10, alignment: .leading)
  }

  private func versionBadge(_ version: String) -> some View {
    RText(version, .caption13, weight: .bold, token: .labelQuaternary)
      .padding(4.5).overlay(RoundedRectangle(cornerRadius: 7).stroke(RColor.separatorSecondary, lineWidth: 1.5))
  }
}

private struct PositionChainBadge: View {
  @Environment(\.colorScheme) private var colorScheme
  let url: URL

  var body: some View {
    let image = AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
      .frame(width: 32, height: 32)
      .offset(x: -6, y: -4)
      .frame(width: 20, height: 20, alignment: .topLeading)
    if colorScheme == .dark { image.clipShape(Circle()) } else { image }
  }
}
