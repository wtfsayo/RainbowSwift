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
  @State private var selectedAsset: WalletAsset?

  private var color: Color {
    let hex = (position.dapp?.colors?.primary ?? position.dapp?.colors?.fallback ?? "FFFFFF").trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    return UInt32(hex, radix: 16).map(Color.init(hex:)) ?? .white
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
            RText(position.dappName.capitalized, .sub15, weight: .heavy, color: color, numberOfLines: 1)
            RText(position.totals.total.display, .heading26, weight: .heavy, numberOfLines: 1)
          }
          Spacer(minLength: 0)
          if let string = position.dapp?.url, let url = URL(string: string), !string.isEmpty {
            Button { openURL(url) } label: {
              RText(L.t("positions.open_dapp") + " 􀮶", .body17, weight: .heavy, color: color)
                .padding(.horizontal, 12).frame(height: 40)
                .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            }.buttonStyle(.pressAnimation())
          }
        }
        Rectangle().fill(RColor.separatorSecondary).frame(height: 1)
        VStack(alignment: .leading, spacing: 20) {
          section(L.t("positions.deposits"), items: position.deposits)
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
  }

  @ViewBuilder private func section(_ title: String, items: [PositionItem]) -> some View {
    if !items.isEmpty {
      RText(title, .body17, weight: .heavy)
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        let asset = item.underlying.first?.asset ?? item.asset
        let owned = model.userAssets?.first { $0.chainId == asset.chainId.value && $0.address.lowercased() == asset.address.lowercased() }
        if let owned {
          Button { selectedAsset = owned } label: { row(item, asset: asset) }
            .buttonStyle(.pressAnimation())
        } else {
          row(item, asset: asset)
        }
      }
    }
  }

  @ViewBuilder private func row(_ item: PositionItem, asset: PlatformAsset) -> some View {
    if item.isLP {
      poolRow(item)
    } else {
      tokenRow(item, asset: asset)
    }
  }

  private func tokenRow(_ item: PositionItem, asset: PlatformAsset) -> some View {
    HStack(spacing: 10) {
      RainbowCoinIcon(icon: asset.iconUrl.flatMap(URL.init(string:)), symbol: asset.symbol)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          RText(item.name.map { "\(asset.symbol) for \($0)" } ?? asset.name, .body17, weight: .semibold, numberOfLines: 1)
          Spacer(minLength: 0)
          RText(item.value.display, .body17, weight: .medium, numberOfLines: 1)
        }
        HStack {
          let quantity = item.underlying.first?.quantity ?? item.quantity
          // convertRawAmountToDecimalFormat(value, decimals = 18): a platform asset may omit decimals.
          RText(AmountFormatting.balanceDisplay(Decimal(string: quantity) ?? 0, decimals: asset.decimals ?? 18, symbol: asset.symbol), .caption13, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
          Spacer(minLength: 0)
          RText(AmountFormatting.percentChange(asset.price?.relativeChange24h ?? 0), .caption13, weight: .medium, resolvedColor: { [self] mode, contextAccent in (asset.price?.relativeChange24h ?? 0) < 0 ? RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) : RColor.Legacy.green })
        }
      }
    }
    .frame(height: 40)
  }

  private func poolRow(_ item: PositionItem) -> some View {
    let assets = Array(item.underlying.prefix(2))
    let title = assets.map(\.asset.symbol).joined(separator: " / ")
      + (item.underlying.count > 2 ? " / Other" : "")
      + (item.name.map { " for \($0)" } ?? "")
    let range: String = switch item.rangeStatus {
    case "in_range": "In Range"
    case "out_of_range": "Out of Range"
    default: "Full Range"
    }
    return HStack(spacing: 10) {
      ZStack {
        ForEach(Array(assets.enumerated()), id: \.offset) { index, underlying in
          RainbowCoinIcon(icon: underlying.asset.iconUrl.flatMap(URL.init(string:)), symbol: underlying.asset.symbol, size: 28)
            .offset(x: index == 0 ? -6 : 6, y: index == 0 ? -6 : 6)
        }
      }.frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          RText(title, .body17, weight: .medium, numberOfLines: 1)
          Spacer(minLength: 0)
          RText(item.value.display, .body17, weight: .medium, numberOfLines: 1)
        }
        HStack(spacing: 6) {
          Circle().fill(item.rangeStatus == "out_of_range" ? RColor.Legacy.red : RColor.Legacy.green)
            .frame(width: 7, height: 7)
          RText(range, .caption13, weight: .semibold, token: .labelTertiary)
          Spacer(minLength: 0)
          if let allocation = item.allocationDisplay {
            RText(allocation, .caption13, weight: .medium, token: .labelSecondary)
          }
        }
      }
    }.frame(height: 40)
  }
}
