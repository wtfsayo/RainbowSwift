// Port of src/components/asset-list/RecyclerAssetList2/ClaimablesListHeader.tsx
// Header: 48 high, horizontal inset 19, 22pt heavy title, 20pt collapsed total.
// Claimable rows: horizontal inset 20, 40pt icon, title 17 semibold, amount 13 semibold,
// value pill 28 high radius 12. Press scale 0.96 opens ClaimClaimablePanel.
import SwiftUI

struct ClaimablesSection: View {
  let address: String
  let store: ClaimablesStore
  @Environment(AppModel.self) private var app
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var isOpen = false
  @State private var selected: AddysClaimable?
  @State private var networks = BackendNetworksStore.currentNetworks
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Group {
      if let claimables = store.claimables, !claimables.isEmpty {
        VStack(spacing: 0) {
          Color.clear.frame(height: 10)
          Button {
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.2)) {
              isOpen.toggle()
              Preference<Bool>.claimablesOpen(address).set(isOpen)
            }
          } label: {
            HStack(spacing: 8) {
              RText(L.t("account.tab_claimables"), .heading22, weight: .heavy)
              Spacer()
              if !isOpen { RText(AmountFormatting.nativeDisplay(claimables.reduce(0) { $0 + $1.totalValue }, currency: currency), .title20, weight: .regular) }
              Image("SettingsCaret").renderingMode(.template).resizable().frame(width: 8, height: 18)
                .rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundStyle(RColor.Legacy.dark).offset(x: -5, y: -1)
            }.padding(.horizontal, 19).frame(height: 48).contentShape(Rectangle())
          }.buttonStyle(.pressAnimation(scaleTo: 1.05))
          Color.clear.frame(height: 3)
          if isOpen {
            ForEach(claimables) { claimable in
              Button { selected = claimable } label: { claimableRow(claimable) }
                .buttonStyle(.pressAnimation(scaleTo: 0.96))
            }
          }
        }
      }
    }
    .task(id: address) {
      isOpen = Preference<Bool>.claimablesOpen(address).value
      if let networks = try? await BackendNetworksClient().fetchNetworks() { self.networks = networks }
    }
    .rainbowSheet(item: $selected) { claimable in
      ClaimClaimablePanel(claimable: claimable, address: address, onClaimed: {
        store.markClaimed(claimable.uniqueID, address: address, currency: NativeCurrency.selected.code)
      }, onSponsoredSettled: {
        let currency = currencyCode
        Task {
          // RN SponsoredClaimableContext.tsx:189-191 refreshes after success or failure.
          do { try await Task.sleep(for: .seconds(20)) } catch { return }
          guard app.account?.address == address, currencyCode == currency,
                let networks = try? await BackendNetworksClient().fetchNetworks(),
                app.account?.address == address, currencyCode == currency else { return }
          await store.load(address: address, currency: currency, chainIds: networks.map(\.id))
        }
      })
    }
  }

  private func claimableRow(_ claimable: AddysClaimable) -> some View {
    HStack(spacing: 12) {
      ZStack(alignment: .bottomLeading) {
        AsyncImage(url: URL(string: claimable.dapp.iconURL)) { image in image.resizable().scaledToFill() }
          placeholder: { RColor.fill }
          .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 11))
          .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(RColor.Wallet.black03, lineWidth: 1))
        if let url = networks.first(where: { $0.id == claimable.network })?.icons?.badgeURL.flatMap(URL.init(string:)) {
          let badge = AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
            .frame(width: 32, height: 32).offset(x: -6, y: -4)
            .frame(width: 20, height: 20, alignment: .topLeading)
          Group {
            if colorScheme == .dark { badge.clipShape(Circle()) } else { badge }
          }.offset(x: -10)
        }
      }
      VStack(alignment: .leading, spacing: 11) {
        RText(claimable.displayName, .body17, weight: .semibold, numberOfLines: 1)
        amountDisplay(claimable)
      }
      Spacer(minLength: 0)
      RText(AmountFormatting.nativeDisplay(claimable.totalValue, currency: currency), .body17, weight: .semibold)
        .padding(.horizontal, 8).frame(height: 28)
        .background(RColor.Wallet.claimCardFill, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(RColor.Wallet.claimCardFill, lineWidth: 1.333))
    }
    .padding(.horizontal, 20).padding(.vertical, 10).contentShape(Rectangle())
  }

  @ViewBuilder private func amountDisplay(_ claimable: AddysClaimable) -> some View {
    if claimable.assets.count == 1, let amount = claimable.assets.first {
      RText(AmountFormatting.balanceDisplay(AmountFormatting.decimalAmount(raw: amount.amount, decimals: amount.asset.decimals) ?? 0, decimals: amount.asset.decimals, symbol: amount.asset.symbol), .caption13, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
    } else {
      let symbols = claimable.displayedSymbols
      if symbols.isEmpty {
        RText("\(claimable.assets.count) Tokens", .caption13, weight: .semibold, token: .labelTertiary, numberOfLines: 1)
      } else {
        HStack(spacing: 4) {
          ForEach(Array(symbols.enumerated()), id: \.offset) { index, symbol in
            if index > 0 {
              RText("|", .caption13, weight: .semibold, color: RColor.Wallet.claimDivider)
            }
            RText(symbol, .caption13, weight: .semibold, token: .labelTertiary)
          }
          if claimable.assets.count > symbols.count {
            RText("|", .caption13, weight: .semibold, color: RColor.Wallet.claimDivider)
            RText("+\(claimable.assets.count - symbols.count)", .caption13, weight: .semibold, token: .labelTertiary)
          }
        }
      }
    }
  }
}

private extension AddysClaimable {
  var displayName: String {
    switch type.replacingOccurrences(of: "_", with: "-") {
    case "rainbow-super-token-creator-fees": return L.t("claimables.panel.creator_lp_fees")
    case "merkl-claimable": return L.t("claimables.panel.merkl_claimable", ["dappName": dapp.name])
    default: return name
    }
  }
  var displayedSymbols: [String] {
    let maxChars = Int((UIScreen.main.bounds.width - 250) / 7)
    var displayed: [String] = []
    var count = 0
    for symbol in assets.map(\.asset.symbol) {
      let length = symbol.count + (displayed.isEmpty ? 0 : 9)
      guard count + length <= maxChars else { break }
      displayed.append(symbol)
      count += length
    }
    return displayed
  }
}
