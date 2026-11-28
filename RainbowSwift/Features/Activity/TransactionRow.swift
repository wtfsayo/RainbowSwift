// Port of src/components/coin-row/FastTransactionCoinRow.tsx
// wholeRow: height 59, horizontal padding 19
// ├── ActivityIcon: 40, top inset 9, optional chain badge
// └── column: marginLeft 10, centered
//     ├── topRow: status icon + 14/19 semibold title, 14/19 value right
//     └── bottomRow: marginTop 10, 16/22 description and amount, tag inset 5
// FastTransactionCoinRow.tsx:79-105,195-208,335-355: description width and contract glyph.
import SwiftUI

struct TransactionRow: View {
  let row: ActivityRowModel
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    switch row.source {
    case .platform(let platform):
      PlatformTransactionRow(row: platform)
    case .pending(let pending):
      HStack(spacing: 10) {
        pendingIcon(pending)
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 2) {
            if pending.resolution == nil {
              ProgressView().controlSize(.mini).tint(RColor.Legacy.appleBlue).frame(width: 12, height: 12)
            } else {
              RText(pending.resolution == "failed" ? "􀀲" : pending.action == "speed_up" ? "􀓎" : pending.action == "cancel" ? "􀁠" : pending.action == "swap" ? "􀖅" : "􀈟",
                    RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .semibold),
                    color: pending.resolution == "failed" ? RColor.Legacy.red : RColor.labelTertiary)
                .offset(y: pending.action == "swap" && pending.resolution != "failed" ? 1 : 0)
            }
            RText(L.t("transactions.type.\(pending.action == "speed_up" ? "speed_up" : pending.action == "cancel" ? "cancel" : pending.action == "swap" ? "swap" : "send").\(pending.resolution == "confirmed" ? "confirmed" : pending.resolution == "failed" ? "failed" : "pending")"), .deprecated14, weight: .semibold, resolvedColor: { [self] mode, contextAccent in pending.resolution == "failed" ? RColor.Legacy.red : pending.resolution == nil ? RColor.Legacy.appleBlue : RForeground.labelTertiary.resolve(mode: mode, accent: contextAccent) })
            Spacer(minLength: 8)
            RText(pending.activityValues(assets: app.userAssets).0, .deprecated14, weight: .regular, token: .labelTertiary, numberOfLines: 1, align: .trailing)
          }
          HStack {
            RText(pending.action == "swap" ? pending.swapOutput.map { "\(pending.symbol) 􀄫 \($0.symbol)" } ?? pending.assetName : pending.assetName, .deprecated16, weight: .regular, token: .label, numberOfLines: 1)
            Spacer(minLength: 8)
            RText(pending.activityValues(assets: app.userAssets).1, .deprecated16, weight: .regular, token: .labelSecondary, numberOfLines: 1, align: .trailing)
          }
        }
        Spacer()
      }
      .padding(.horizontal, 19)
      .frame(height: 59)
      .accessibilityElement(children: .combine)
    }
  }

  @ViewBuilder private func pendingIcon(_ pending: PendingSend) -> some View {
    let badge = pending.chainID == 1 ? nil : BackendNetworksStore.shared.networks.first(where: { $0.id == pending.chainID })?.icons?.badgeURL.flatMap(URL.init(string:))
    if pending.action == "swap", let output = pending.swapOutput,
       let outIcon = pending.iconURL, let inIcon = output.iconURL {
      ZStack(alignment: .topLeading) {
        RainbowCoinIcon(icon: outIcon, symbol: pending.symbol, size: 30)
        RainbowCoinIcon(icon: inIcon, symbol: output.symbol, size: 34)
          .padding(2).background(RColor.surfacePrimary, in: Circle())
          .offset(x: 4, y: 4)
      }
      .frame(width: 40, height: 40)
      .overlay(alignment: .bottomLeading) {
        chainBadge(badge, x: -9)
      }
    } else if pending.assetType == "nft" {
      Group {
        if let url = pending.iconURL {
          AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { RColor.fillSecondary }
        } else {
          RoundedRectangle(cornerRadius: 10).fill(RColor.fillSecondary)
            .overlay(RText("􀏆", RainbowType(size: 16, lineHeight: 20, tracking: 0, weight: .bold), token: .labelQuaternary))
            .rainbowBackgroundMode(.fillSecondary)
            .opacity(colorScheme == .dark ? 0.5 : 0.75)
        }
      }
      .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
      .rainbowShadow([
        ShadowLayer(x: 0, y: 2, blur: 3, color: .black, opacity: 0.02),
        ShadowLayer(x: 0, y: 6, blur: 9, color: .black, opacity: 0.24),
      ])
      .overlay(alignment: .bottomLeading) { chainBadge(badge) }
    } else {
      RainbowCoinIcon(icon: pending.iconURL, symbol: pending.symbol, size: 40, chainBadge: badge)
    }
  }

  @ViewBuilder private func chainBadge(_ url: URL?, x: CGFloat = -10) -> some View {
    if let url {
      let image = AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
        .frame(width: 32, height: 32)
        .offset(x: -6, y: -4)
        .frame(width: 20, height: 20, alignment: .topLeading)
      Group {
        if colorScheme == .dark { image.clipShape(Circle()) } else { image }
      }
      .offset(x: x)
    }
  }
}

private struct PlatformTransactionRow: View {
  let row: PlatformActivityRowModel
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(spacing: 10) {
      activityIcon
        .frame(width: 40, height: 59, alignment: .top)
      VStack(spacing: 10) {
        HStack(spacing: 2) {
          if row.transaction.status == "pending" {
            ProgressView().controlSize(.mini).tint(statusColor).frame(width: 12, height: 12)
          } else {
            RText(row.transaction.status == "failed" ? "􀀲" : statusIcon,
                  RainbowType(size: 12, lineHeight: 16, tracking: 0, weight: .semibold),
                  color: statusColor)
              .offset(y: row.type == "swap" ? 1 : row.type == "mint" ? -1 : 0)
          }
          RText(row.title, .deprecated14, weight: .semibold, color: statusColor, numberOfLines: 1)
          Spacer(minLength: 8)
          RText(row.values.0, .deprecated14, weight: .regular, token: .labelTertiary, numberOfLines: 1, align: .trailing)
        }
        .offset(y: row.tag == nil ? 0 : -1)
        GeometryReader { geometry in
          HStack(alignment: .bottom, spacing: 6) {
            HStack(spacing: 6) {
              RText(description, .deprecated16, weight: .regular, token: .label, numberOfLines: 1)
              if let tag = row.tag, !tag.isEmpty {
                RText(tag, .caption13, weight: .regular, token: .labelTertiary, numberOfLines: 1)
                  .fixedSize()
                  .padding(5)
                  .overlay(RoundedRectangle(cornerRadius: 8).stroke(RColor.label.opacity(0.2), lineWidth: 1.5))
              }
            }
            .fixedSize(horizontal: row.tag != nil, vertical: false)
            .frame(maxWidth: geometry.size.width / 2, alignment: .leading)
            Spacer(minLength: 16)
            RText(row.values.1, .deprecated16, weight: .regular, resolvedColor: { [self] mode, contextAccent in (row.values.1.contains("+") ? RForeground.green : RForeground.labelSecondary).resolve(mode: mode, accent: contextAccent) }, numberOfLines: 1, align: .trailing)
              .fixedSize(horizontal: true, vertical: false)
          }
        }
        .frame(height: 22)
        .offset(y: row.tag == nil ? 0 : -4)
      }
      .frame(maxWidth: .infinity)
      .offset(y: 5)
    }
    .padding(.horizontal, 19)
    .frame(height: 59)
    .accessibilityElement(children: .combine)
  }

  private var description: String {
    guard row.type == "purchase" else { return row.description }
    return PendingCashPurchaseStore.find(id: row.id)?.description ?? row.description
  }

  @ViewBuilder private var activityIcon: some View {
    let asset = row.asset
    let contractIcon = row.type != "approve" && row.type != "launch" && !(row.transaction.meta?.contractName?.isEmpty ?? true)
      ? row.transaction.meta?.contractIconUrl : nil
    let icon = contractIcon ?? asset?.iconUrl
    let badge = row.transaction.chainId.value == 1 ? nil : row.network?.icons?.badgeURL.flatMap(URL.init(string:))
    if row.type == "delegate" || row.type == "revoke_delegation" {
      Image(row.type == "delegate" ? "smartWalletIcon" : "smartWalletRevoke")
        .resizable().scaledToFit().frame(width: 40, height: 40)
        .overlay(alignment: .bottomLeading) { chainBadge(badge) }
        .padding(.top, 9)
    } else if ["swap", "wrap", "unwrap"].contains(row.type),
       let incoming = row.changes.first(where: { $0.direction == "in" })?.asset,
       let outgoing = row.changes.first(where: { $0.direction == "out" })?.asset,
       let inIcon = incoming.iconUrl.flatMap(URL.init(string:)),
       let outIcon = outgoing.iconUrl.flatMap(URL.init(string:)) {
      ZStack(alignment: .topLeading) {
        RainbowCoinIcon(icon: outIcon, symbol: outgoing.symbol ?? "", size: 30)
        RainbowCoinIcon(icon: inIcon, symbol: incoming.symbol ?? "", size: 34)
          .padding(2).background(RColor.surfacePrimary, in: Circle())
          .offset(x: 4, y: 4)
      }
      .frame(width: 40, height: 40)
      .overlay(alignment: .bottomLeading) {
        chainBadge(row.transaction.chainId.value == 1 ? nil : badgeURL(for: incoming.chainId?.value), x: -9)
      }
      .padding(.top, 9)
    } else if let contractIcon, let url = URL(string: contractIcon) {
      RainbowCoinIcon(icon: url, symbol: asset?.symbol ?? "", color: assetColor, size: 40, chainBadge: (asset?.chainId?.value ?? 1) == 1 ? nil : badgeURL(for: asset?.chainId?.value))
        .padding(.top, 9)
    } else if row.type == "contract_interaction" && contractIcon == nil {
      RoundedRectangle(cornerRadius: 10).fill(RColor.fillSecondary)
        .overlay(RText("􀎭", RainbowType(size: 16, lineHeight: 20, tracking: 0, weight: .bold), token: .labelQuaternary))
        .rainbowBackgroundMode(.fillSecondary)
        .opacity(colorScheme == .dark ? 0.5 : 0.75)
        .frame(width: 40, height: 40).padding(.top, 9)
    } else if asset?.type == "nft" {
      Group {
        if let icon = asset?.iconUrl ?? asset?.imageUrl, let url = URL(string: icon) {
          AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { RColor.fillSecondary }
        } else {
          RoundedRectangle(cornerRadius: 10).fill(RColor.fillSecondary)
            .overlay(RText("􀏆", RainbowType(size: 16, lineHeight: 20, tracking: 0, weight: .bold), token: .labelQuaternary))
            .rainbowBackgroundMode(.fillSecondary)
            .opacity(colorScheme == .dark ? 0.5 : 0.75)
        }
      }
      .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 10))
      .rainbowShadow([
        ShadowLayer(x: 0, y: 2, blur: 3, color: .black, opacity: 0.02),
        ShadowLayer(x: 0, y: 6, blur: 9, color: asset?.color.flatMap { UInt32($0.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) }.map { Color(hex: $0) } ?? .black, opacity: 0.24),
      ])
      .overlay(alignment: .bottomLeading) { chainBadge(badge) }
      .padding(.top, 9)
    } else {
      RainbowCoinIcon(icon: icon.flatMap(URL.init(string:)), symbol: asset?.symbol ?? "", color: assetColor, size: 40, chainBadge: badge)
        .padding(.top, 9)
    }
  }

  private func badgeURL(for chainID: Int?) -> URL? {
    guard let chainID, chainID != 0 else { return nil }
    let network = row.network?.id == chainID ? row.network : BackendNetworksStore.shared.networks.first { $0.id == chainID }
    return network?.icons?.badgeURL.flatMap(URL.init(string:))
  }

  @ViewBuilder private func chainBadge(_ url: URL?, x: CGFloat = -10) -> some View {
    if let url {
      let image = AsyncImage(url: url) { image in image.resizable().scaledToFit() } placeholder: { Color.clear }
        .frame(width: 32, height: 32)
        .offset(x: -6, y: -4)
        .frame(width: 20, height: 20, alignment: .topLeading)
      Group {
        if colorScheme == .dark {
          image.clipShape(Circle())
        } else {
          image
        }
      }
      .offset(x: x)
    }
  }
  private var assetColor: Color? {
    guard let hex = row.asset?.colors?.primary ?? row.asset?.colors?.fallback,
          let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return nil }
    return Color(hex: value)
  }
  private var statusColor: Color {
    row.transaction.status == "pending" ? RColor.Legacy.appleBlue : row.transaction.status == "failed" ? RColor.Legacy.red : RColor.labelTertiary
  }
  private var statusIcon: String {
    switch row.type {
    case "airdrop": return "􀐚"
    case "approve", "delegate": return "􀁢"
    case "contract_interaction": return "􀉆"
    case "receive", "claim", "borrow", "deployment": return "􀄩"
    case "send": return "􀈟"
    case "swap": return "􀖅"
    case "bid": return "􀑍"
    case "burn": return "􀙬"
    case "mint": return "􀫸"
    case "purchase": return "􀍣"
    case "sale": return "􀋡"
    case "wrap", "unwrap": return "􀑉"
    case "cancel": return "􀁠"
    case "bridge", "repay": return "􀄹"
    case "stake", "deposit": return "􀄷"
    case "unstake", "withdraw": return "􀄲"
    case "revoke", "revoke_delegation": return "􀁎"
    case "speed_up", "launch": return "􀓎"
    default: return ""
    }
  }
}
